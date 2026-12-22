import Foundation

/// Reads `firebase/database.rules.json` and checks values against its `.validate` rules, so
/// tests can prove that what the app writes would be accepted, without a running emulator.
///
/// It understands the expressions the rules file uses (type checks, lengths, number ranges,
/// regular expressions, required children, enum lists and `=== $id`). Anything else is reported
/// as a problem, so the checker never quietly passes a rule it can't read.
/// `RealtimeStoreIntegrationTests` covers the same ground against the real emulator.
struct RulesChecker {
    let rules: [String: Any]

    static let fileURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "firebase/database.rules.json")

    /// The rules file without its `//` comment lines, as JSON.
    static func load() throws -> RulesChecker {
        let text = try String(contentsOf: fileURL, encoding: .utf8)
        let json = text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        guard let object = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let rules = object["rules"] as? [String: Any] else {
            throw NSError(domain: "RulesChecker", code: 1, userInfo: [NSLocalizedDescriptionKey: "No \"rules\" object"])
        }
        return RulesChecker(rules: rules)
    }

    /// The rule node at a path like "users/$uid/designs/$id/layers/$index".
    func node(_ path: String) -> [String: Any]? {
        var current: Any = rules
        for part in path.split(separator: "/") {
            guard let object = current as? [String: Any], let next = object[String(part)] else { return nil }
            current = next
        }
        return current as? [String: Any]
    }

    /// Everything the rules would reject in `value` written at `path` (e.g. "users/U/designs/D1").
    func problems(writing value: Any, at path: String) -> [String] {
        var node: [String: Any] = rules
        var variables: [String: String] = [:]
        for part in path.split(separator: "/").map(String.init) {
            guard let (_, next, variable) = child(of: node, named: part) else { return ["\(path): no rule for \"\(part)\""] }
            if let variable { variables[variable] = part }
            guard let object = next as? [String: Any] else { return ["\(path): \"\(part)\" is closed"] }
            node = object
        }
        return check(value, node: node, path: path, variables: variables)
    }

    /// The named child, or the `$wildcard` child (with its variable name).
    private func child(of node: [String: Any], named key: String) -> (String, Any, String?)? {
        if let exact = node[key] { return (key, exact, nil) }
        if let wildcard = node.keys.first(where: { $0.hasPrefix("$") }), let value = node[wildcard] {
            return (wildcard, value, wildcard)
        }
        return nil
    }

    private func check(_ value: Any, node: [String: Any], path: String, variables: [String: String]) -> [String] {
        var problems: [String] = []
        if let validate = node[".validate"] {
            if let flag = validate as? Bool {
                if !flag { problems.append("\(path): not allowed") }
            } else if let expression = validate as? String {
                problems += evaluate(expression, value: value, path: path, variables: variables)
            }
        }
        let children: [(String, Any)]
        if let object = value as? [String: Any] {
            children = object.map { ($0.key, $0.value) }
        } else if let list = value as? [Any] {
            children = list.enumerated().map { (String($0.offset), $0.element) }
        } else {
            children = []
        }
        for (key, childValue) in children {
            guard let (_, rule, variable) = child(of: node, named: key) else {
                problems.append("\(path)/\(key): no rule allows this field")
                continue
            }
            var inner = variables
            if let variable { inner[variable] = key }
            if let flag = rule as? Bool {
                if !flag { problems.append("\(path)/\(key): not allowed") }
            } else if let ruleNode = rule as? [String: Any] {
                problems += check(childValue, node: ruleNode, path: "\(path)/\(key)", variables: inner)
            }
        }
        return problems
    }

    // MARK: - Expressions

    private func evaluate(_ expression: String, value: Any, path: String, variables: [String: String]) -> [String] {
        // An enum list: newData.val() === 'a' || newData.val() === 'b' …
        if expression.contains("||") {
            let allowed = Self.enumValues(in: expression)
            guard !allowed.isEmpty else { return ["\(path): can't read rule \(expression)"] }
            guard let string = value as? String, allowed.contains(string) else {
                return ["\(path): \(value) is not one of \(allowed.sorted())"]
            }
            return []
        }
        var problems: [String] = []
        for term in expression.components(separatedBy: " && ") {
            if let failure = evaluateTerm(term.trimmingCharacters(in: .whitespaces), value: value, variables: variables) {
                problems.append("\(path): \(failure)")
            }
        }
        return problems
    }

    /// nil when the term holds, otherwise why not.
    private func evaluateTerm(_ term: String, value: Any, variables: [String: String]) -> String? {
        let string = value as? String
        let number = Self.number(value)

        switch term {
        case "newData.isString()": return string == nil ? "\(value) is not text" : nil
        case "newData.isNumber()": return number == nil ? "\(value) is not a number" : nil
        case "newData.isBoolean()": return Self.isBoolean(value) ? nil : "\(value) is not true/false"
        default: break
        }
        if let match = Self.capture(#"^newData\.val\(\)\.length (>=|<=) (\d+)$"#, in: term) {
            guard let string else { return "\(value) is not text" }
            let length = string.utf16.count, limit = Int(match[1])!
            return (match[0] == ">=" ? length >= limit : length <= limit) ? nil : "length \(length) breaks \(term)"
        }
        if let match = Self.capture(#"^newData\.val\(\) (>=|<=) (-?[\d.]+)$"#, in: term) {
            guard let number else { return "\(value) is not a number" }
            let limit = Double(match[1])!
            return (match[0] == ">=" ? number >= limit : number <= limit) ? nil : "\(number) breaks \(term)"
        }
        if let match = Self.capture(#"^newData\.val\(\)\.matches\(/(.+)/\)$"#, in: term) {
            guard let string else { return "\(value) is not text" }
            return Self.matches(string, pattern: match[0]) ? nil : "\"\(string)\" doesn't match /\(match[0])/"
        }
        if let match = Self.capture(#"^(\$\w+)\.matches\(/(.+)/\)$"#, in: term) {
            guard let key = variables[match[0]] else { return "unknown \(match[0])" }
            return Self.matches(key, pattern: match[1]) ? nil : "key \"\(key)\" doesn't match /\(match[1])/"
        }
        if let match = Self.capture(#"^newData\.val\(\) === (\$\w+)$"#, in: term) {
            return string == variables[match[0]] ? nil : "\(value) isn't the key \(variables[match[0]] ?? "?")"
        }
        if let match = Self.capture(#"^newData\.hasChildren\(\[(.+)\]\)$"#, in: term) {
            let required = Self.quoted(in: match[0])
            guard let object = value as? [String: Any] else { return "\(value) has no children" }
            let missing = required.filter { object[$0] == nil }
            return missing.isEmpty ? nil : "missing \(missing)"
        }
        return "can't read rule term \(term)"
    }

    // MARK: - Helpers

    static func enumValues(in expression: String) -> Set<String> {
        Set(quoted(in: expression))
    }

    private static func quoted(in text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"'([^']*)'"#)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    private static func capture(_ pattern: String, in text: String) -> [String]? {
        let regex = try! NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }

    private static func matches(_ string: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        return regex.firstMatch(in: string, range: NSRange(string.startIndex..., in: string)) != nil
    }

    private static func isBoolean(_ value: Any) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private static func number(_ value: Any) -> Double? {
        guard let number = value as? NSNumber, !isBoolean(value) else { return nil }
        return number.doubleValue
    }
}
