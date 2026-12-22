import SwiftUI
import UIKit

/// Ask AI: type what the post is for (or tap a quick ask) and get ideas in the shop's language.
/// Text ideas can be put on the design; captions are copied to paste into WhatsApp or Instagram.
struct IdeasSheet: View {
    @Environment(\.dismiss) private var dismiss

    let design: Design
    let profile: BusinessProfile
    let provider: any IdeasProviding
    /// What can be asked for here; the first is selected.
    let kinds: [IdeaKind]
    /// The button that puts a text idea on the design ("Add" or "Use"), if there is one.
    var applyTitle = "Add"
    var apply: ((String) -> Void)?

    @State private var kind: IdeaKind
    @State private var request = ""
    @State private var language: String
    @State private var phase: Phase = .idle
    @State private var task: Task<Void, Never>?
    @State private var copied: Int?
    @FocusState private var typing: Bool

    private enum Phase: Equatable {
        case idle, loading
        case done([String])
        case failed(String)
    }

    init(design: Design, profile: BusinessProfile, provider: any IdeasProviding, kinds: [IdeaKind],
         applyTitle: String = "Add", apply: ((String) -> Void)? = nil) {
        self.design = design
        self.profile = profile
        self.provider = provider
        self.kinds = kinds.isEmpty ? [.text] : kinds
        self.applyTitle = applyTitle
        self.apply = apply
        _kind = State(initialValue: self.kinds[0])
        _language = State(initialValue: TemplateLanguage.with(code: design.language).code)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if kinds.count > 1 {
                        Picker("What do you need?", selection: $kind) {
                            ForEach(kinds) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("ideas-kind")
                    }
                    askCard
                    quickAsks
                    results
                    note
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("Ask AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .accessibilityIdentifier("ideas-close")
                }
            }
            .onChange(of: kind) { _, _ in
                task?.cancel()
                phase = .idle
            }
            .onDisappear { task?.cancel() }
        }
        .tint(Theme.brand)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Asking

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(kind.placeholder, text: $request, axis: .vertical)
                .lineLimit(2...4)
                .focused($typing)
                .submitLabel(.go)
                .onSubmit { ask() }
                .onChange(of: request) { _, value in
                    if value.utf16.count > IdeaRequest.maxRequestLength { request = value.clipped(utf16: IdeaRequest.maxRequestLength) }
                }
                .accessibilityIdentifier("ideas-input")
            HStack(spacing: 10) {
                Menu {
                    Picker("Language", selection: $language) {
                        ForEach(TemplateLanguage.all) { language in
                            Text("\(language.nativeName) · \(language.name)").tag(language.code)
                        }
                    }
                } label: {
                    Label(TemplateLanguage.with(code: language).nativeName, systemImage: "globe")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Theme.raised, in: Capsule())
                }
                .accessibilityLabel("Language: \(TemplateLanguage.with(code: language).name)")
                .accessibilityIdentifier("ideas-language")
                Spacer()
                Button { ask() } label: {
                    Label("Get ideas", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Theme.brandFill.opacity(phase == .loading ? 0.5 : 1), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(phase == .loading)
                .accessibilityIdentifier("ideas-ask")
            }
        }
        .card(padding: 14)
    }

    private var quickAsks: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(kind.quickAsks, id: \.self) { quick in
                    FilterChip(title: quick, leading: nil, isSelected: false) { ask(quick) }
                        .disabled(phase == .loading)
                }
            }
            .padding(.horizontal, Theme.gutter)
        }
        .padding(.horizontal, -Theme.gutter)
    }

    private func ask(_ quick: String? = nil) {
        if let quick { request = quick }
        typing = false
        copied = nil
        let body = IdeaRequest(kind: kind, language: language, request: request, profile: profile, design: design)
        task?.cancel()
        phase = .loading
        task = Task {
            do {
                let ideas = try await provider.ideas(for: body)
                guard !Task.isCancelled else { return }
                withAnimation(.snappy) { phase = .done(ideas) }
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed(error.userMessage)
            }
        }
    }

    // MARK: - Results

    @ViewBuilder
    private var results: some View {
        switch phase {
        case .idle:
            Label(kind == .text ? "Say what the post is for, or tap Get ideas to use what's already on the design."
                                : "Say what you're posting about, or tap Get ideas to use what's on the design.",
                  systemImage: "lightbulb")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        case .loading:
            VStack(alignment: .leading, spacing: 12) {
                ForEach(0..<3, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surface)
                        .frame(height: kind == .text ? 64 : 110)
                        .overlay(alignment: .leading) {
                            if index == 0 {
                                Label("Writing ideas…", systemImage: "sparkles")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.muted)
                                    .padding(.horizontal, 16)
                                    .symbolEffect(.pulse)
                            }
                        }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Writing ideas")
        case .failed(let message):
            VStack(alignment: .leading, spacing: 12) {
                Label(message, systemImage: "exclamationmark.bubble")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Button("Try again") { ask() }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("ideas-retry")
            }
            .card(padding: 16)
        case .done(let ideas):
            VStack(spacing: 12) {
                ForEach(Array(ideas.enumerated()), id: \.offset) { index, idea in
                    ideaCard(idea, index: index)
                }
                Button { ask() } label: {
                    Label("More ideas", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.top, 2)
                .accessibilityIdentifier("ideas-more")
            }
        }
    }

    private var isRightToLeft: Bool { TemplateLanguage.with(code: language).isRightToLeft }

    private func ideaCard(_ idea: String, index: Int) -> some View {
        VStack(alignment: isRightToLeft ? .trailing : .leading, spacing: 12) {
            Text(idea)
                .font(kind == .text ? .title3.weight(.semibold) : .body)
                .multilineTextAlignment(isRightToLeft ? .trailing : .leading)
                .frame(maxWidth: .infinity, alignment: isRightToLeft ? .trailing : .leading)
                .textSelection(.enabled)
                .accessibilityIdentifier("idea-\(index)")
            HStack(spacing: 10) {
                Spacer()
                Button { copy(idea, index: index) } label: {
                    Label(copied == index ? "Copied" : "Copy", systemImage: copied == index ? "checkmark" : "doc.on.doc")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.brand.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.brand)
                .accessibilityIdentifier("idea-copy-\(index)")
                if kind == .text, let apply {
                    Button {
                        apply(idea)
                        dismiss()
                    } label: {
                        Label(applyTitle, systemImage: applyTitle == "Add" ? "plus" : "arrow.turn.down.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Theme.brandFill, in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("idea-apply-\(index)")
                }
            }
        }
        .card(padding: 16)
    }

    private func copy(_ idea: String, index: Int) {
        UIPasteboard.general.string = idea
        withAnimation(.snappy) { copied = index }
        Task {
            try? await Task.sleep(for: .seconds(2))
            if copied == index { withAnimation(.snappy) { copied = nil } }
        }
    }

    private var note: some View {
        Text("Ideas are written by AI, so check prices, dates and spelling before you post. Your request, your shop's name and place, and the words on this design are sent to make them. Photos never are.")
            .font(.caption)
            .foregroundStyle(Theme.muted)
            .padding(.top, 4)
    }
}
