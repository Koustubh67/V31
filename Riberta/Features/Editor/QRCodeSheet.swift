import SwiftUI

/// Type a link, phone number or text, see the code, and put it on the design.
struct QRCodeSheet: View {
    @Environment(\.dismiss) private var dismiss

    let profile: BusinessProfile
    /// "Add" for a new code, "Change" for one already on the design.
    let applyTitle: String
    let apply: (UIImage) -> Void

    @State private var content: QRContent = .link
    @State private var input: String
    @FocusState private var typing: Bool

    init(profile: BusinessProfile, applyTitle: String, apply: @escaping (UIImage) -> Void) {
        self.profile = profile
        self.applyTitle = applyTitle
        self.apply = apply
        _input = State(initialValue: QRContent.link.suggestion(for: profile))
    }

    private var code: UIImage? { content.payload(input).flatMap { QRCode.image($0) } }

    var body: some View {
        let code = code
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("What it opens", selection: $content) {
                        ForEach(QRContent.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("qr-kind")

                    VStack(alignment: .leading, spacing: 8) {
                        field
                            .padding(14)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Text(content.hint)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    preview(code)
                }
                .padding(Theme.gutter)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(applyTitle) {
                        guard let code else { return }
                        apply(code)
                        dismiss()
                    }
                    .disabled(code == nil)
                    .accessibilityIdentifier("qr-apply")
                }
            }
            .onChange(of: content) { _, new in
                typing = false
                input = new.suggestion(for: profile)
            }
        }
        .tint(Theme.brand)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var field: some View {
        TextField(content.placeholder, text: $input, axis: content == .text ? .vertical : .horizontal)
            .lineLimit(content == .text ? 4 : 1)
            .keyboardType(content == .link ? .URL : (content == .phone ? .phonePad : .default))
            .textInputAutocapitalization(content == .text ? .sentences : .never)
            .autocorrectionDisabled(content != .text)
            .focused($typing)
            .onChange(of: input) { _, value in
                if value.utf16.count > QRContent.maxLength { input = value.clipped(utf16: QRContent.maxLength) }
            }
            .accessibilityIdentifier("qr-input")
            // A new field per kind, so the keyboard changes with it.
            .id(content)
    }

    private func preview(_ code: UIImage?) -> some View {
        VStack(spacing: 12) {
            Group {
                if let code {
                    Image(uiImage: code)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .accessibilityLabel("QR code preview")
                        .accessibilityIdentifier("qr-preview")
                } else {
                    Image(systemName: "qrcode")
                        .font(.system(size: 90))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.surface)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 220, height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(status(code))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func status(_ code: UIImage?) -> String {
        if code != nil { return "Scan it with a phone camera to check it before you print." }
        if input.trimmed.isEmpty { return "Your code shows here as you type." }
        switch content {
        case .link: return "Type a full web address, like yourshop.com."
        case .phone: return "Type a phone number, digits only."
        case .text: return "This code couldn't be made. Try shorter text."
        }
    }
}
