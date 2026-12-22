import Foundation

/// Converts models to and from Realtime Database values (JSON-shaped dictionaries).
///
/// Dates are stored as milliseconds since 1970, a plain number that the security rules can
/// check and queries can range over. Optional values that
/// are nil are left out, and the models decode missing collections as empty, because the
/// Realtime Database drops empty arrays and maps.
enum DatabaseCoding {
    static func encode<T: Encodable>(_ value: T) throws -> Any {
        let encoder = JSONEncoder()
        // Whole milliseconds, so stored dates are integers.
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Int64(milliseconds(date)))
        }
        return try JSONSerialization.jsonObject(with: encoder.encode(value), options: [.fragmentsAllowed])
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: Any?) throws -> T {
        guard let value, !(value is NSNull), JSONSerialization.isValidJSONObject(value) || value is String || value is NSNumber else {
            throw DecodingError.valueNotFound(T.self, .init(codingPath: [], debugDescription: "No value in the database"))
        }
        let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(T.self, from: data)
    }

    /// The stored form of a date, for queries and partial updates.
    static func milliseconds(_ date: Date) -> Double {
        (date.timeIntervalSince1970 * 1000).rounded()
    }
}
