import DomCore
import SwiftUI

/// One letter's way to Claude and back: the how-to without a key, the cleaned text to check, Claude reading, the answer
/// with the real details back in place, or what went wrong and the one next step. Only Send and explain or Try Again
/// sends; Try Again sends the same cleaned text again.
struct ExplainSheet: View {
    enum Stage: Equatable {
        case preparing
        case prepared(ExplainModel.Preparation)
        case sending
        case answer(ExplainModel.Answer)
        case failed(ExplainError)
    }

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let details: DocumentDetails
    let openSettings: () -> Void
    @State private var stage = Stage.preparing

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .frame(maxWidth: DomTheme.readableWidth, alignment: .leading)
                    .frame(maxWidth: .infinity)
                    .padding(24)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                buttons
                    .frame(maxWidth: DomTheme.readableWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(DomTheme.paper)
            }
            .background(DomTheme.paper)
            .navigationTitle("Explain this letter")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
        #endif
        .interactiveDismissDisabled(stage == .sending)
        .sensoryFeedback(.success, trigger: stage) { _, new in if case .answer = new { true } else { false } }
        .sensoryFeedback(.warning, trigger: stage) { _, new in if case .failed = new { true } else { false } }
        .accessibilityIdentifier("explain-sheet")
        .task {
            if let answer = model.explain.answers[details.id] {
                stage = .answer(answer)
            } else {
                stage = .prepared(await model.explain.prepare(details))
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch stage {
        case .preparing:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 200)
        case .prepared(.noKey):
            noKey
        case .prepared(.noText):
            message("Dom hasn't read this letter's text yet.")
        case .prepared(.downloading):
            message("Getting the text from iCloud… Try again in a minute.")
        case .prepared(.tooLong), .failed(.tooLong):
            message("This letter is too long to explain at once.")
        case .prepared(.ready(let letter)):
            preview(letter)
        case .sending:
            VStack(spacing: 16) {
                ProgressView()
                Text("Claude is reading…")
                    .font(.headline)
                    .foregroundStyle(DomTheme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 200)
            .accessibilityElement(children: .combine)
        case .answer(let answer):
            answerView(answer)
        case .failed(let error):
            message(Self.text(for: error), isProblem: true)
        }
    }

    private var noKey: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Add your Claude key")
            VStack(alignment: .leading, spacing: 12) {
                step(1, "Make an account at console.anthropic.com.")
                step(2, "Add prepaid credit (at least $5).")
                step(3, "Create a key and paste it in Settings › Explain letters.")
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number).")
                .font(.body.weight(.semibold))
                .monospacedDigit()
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(DomTheme.ink)
        .accessibilityElement(children: .combine)
    }

    private func preview(_ letter: CleanedLetter) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                heading("Send to Claude (Anthropic)?")
                let about = [details.sender, details.type].compactMap { $0 }
                if !about.isEmpty {
                    Text(about.joined(separator: " · "))
                        .foregroundStyle(DomTheme.muted)
                }
                Text(Self.sizeLine(pages: details.pageCount, hidden: letter.swaps.count))
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            Text(Self.chipped(letter.text))
                .font(.callout)
                .foregroundStyle(DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(DomTheme.surface, in: .rect(cornerRadius: 20, style: .continuous))
                .accessibilityLabel(Self.spoken(letter.text))
                .accessibilityIdentifier("cleaned-text")
            Text(Self.notSent(letter))
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("not-sent")
        }
    }

    private func answerView(_ answer: ExplainModel.Answer) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("What this letter says")
            // Verbatim: no Markdown and nothing tappable, whatever the letter made Claude write.
            Text(verbatim: answer.text)
                .foregroundStyle(DomTheme.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("explain-answer")
            Text("Explained by Claude from the cleaned text, \(DomFormat.day(Day(date: answer.date), withYear: true)).")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
    }

    private func message(_ text: String, isProblem: Bool = false) -> some View {
        Label {
            Text(text)
                .foregroundStyle(DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: isProblem ? "exclamationmark.circle" : "info.circle")
                .foregroundStyle(isProblem ? DomTheme.error : DomTheme.muted)
        }
        .font(.body)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("explain-message")
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Buttons

    @ViewBuilder
    private var buttons: some View {
        switch stage {
        case .preparing:
            EmptyView()
        case .prepared(.noKey):
            VStack(spacing: 8) {
                Button("Open Settings", action: settings).buttonStyle(PrimaryButtonStyle())
                Button("Not now") { dismiss() }.buttonStyle(SecondaryButtonStyle(isMain: true))
            }
        case .prepared(.ready(let letter)):
            VStack(spacing: 8) {
                Button("Send and explain") { send { await model.explain.confirm(letter, for: details.id) } }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Cancel") { dismiss() }.buttonStyle(SecondaryButtonStyle(isMain: true))
            }
        case .sending:
            Button("Cancel") {
                model.explain.cancel()
                dismiss()
            }
            .buttonStyle(SecondaryButtonStyle(isMain: true))
        case .answer:
            Button("Done") { dismiss() }.buttonStyle(PrimaryButtonStyle())
        case .failed(let error):
            switch Self.next(for: error) {
            case .tryAgain:
                VStack(spacing: 8) {
                    Button("Try Again") { send { await model.explain.tryAgain() } }.buttonStyle(PrimaryButtonStyle())
                    Button("Close") { dismiss() }.buttonStyle(SecondaryButtonStyle(isMain: true))
                }
            case .openSettings:
                VStack(spacing: 8) {
                    Button("Open Settings", action: settings).buttonStyle(PrimaryButtonStyle())
                    Button("Close") { dismiss() }.buttonStyle(SecondaryButtonStyle(isMain: true))
                }
            case .close:
                Button("Close") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            }
        case .prepared:
            Button("Close") { dismiss() }.buttonStyle(PrimaryButtonStyle())
        }
    }

    private func settings() {
        openSettings()
        dismiss()
    }

    private func send(_ request: @escaping () async -> ExplainModel.Outcome) {
        stage = .sending
        Task {
            switch await request() {
            case .answer(let answer): stage = .answer(answer)
            case .failed(let error): stage = .failed(error)
            case .cancelled: dismiss()
            }
        }
    }

    // MARK: Words

    private enum Next {
        case tryAgain, openSettings, close
    }

    private static func next(for error: ExplainError) -> Next {
        switch error {
        case .offline, .timeout, .busy, .claudeDown, .noAnswer, .failed, .keyLocked: .tryAgain
        case .keyRefused, .keyNotAllowed: .openSettings
        case .noCredit, .refused, .tooLong: .close
        }
    }

    static func text(for error: ExplainError) -> String {
        switch error {
        case .offline: "No internet connection. Try again when you're online."
        #if os(macOS)
        case .keyLocked: "Unlock your Mac to use this."
        #else
        case .keyLocked: "Unlock your iPhone to use this."
        #endif
        case .keyRefused, .keyNotAllowed: "Claude didn't accept your key. Check it in Settings › Explain letters."
        case .noCredit: "Your Claude credit has run out. Add credit at console.anthropic.com."
        case .busy, .claudeDown, .timeout: "Claude is busy right now. Try again in a minute."
        case .refused: "Claude couldn't explain this letter."
        case .tooLong: "This letter is too long to explain at once."
        case .noAnswer, .failed: "Something went wrong. Nothing was saved."
        }
    }

    /// "1 page of text · 9 details hidden"
    static func sizeLine(pages: Int?, hidden: Int) -> String {
        let details = hidden == 1 ? "1 detail hidden" : "\(hidden) details hidden"
        guard let pages else { return details }
        return "\(pages == 1 ? "1 page" : "\(pages) pages") of text · \(details)"
    }

    /// "Not sent: the scan, and the 9 details above (2 names, 1 address, 1 IBAN)."
    static func notSent(_ letter: CleanedLetter) -> String {
        switch letter.swaps.count {
        case 0: "Not sent: the scan. Dom found no details to hide."
        case 1: "Not sent: the scan, and the detail above (\(letter.summary))."
        case let count: "Not sent: the scan, and the \(count) details above (\(letter.summary))."
        }
    }

    private static let placeholder = /\[([A-Z ]+) (\d+)\]/

    /// The cleaned text with each placeholder drawn as an ink chip that doesn't break across lines.
    static func chipped(_ text: String) -> AttributedString {
        var result = AttributedString()
        var rest = text[...]
        while let match = rest.firstMatch(of: placeholder) {
            result += AttributedString(String(rest[..<match.range.lowerBound]))
            var chip = AttributedString("\u{00A0}" + match.output.0.replacingOccurrences(of: " ", with: "\u{00A0}") + "\u{00A0}")
            chip.backgroundColor = DomTheme.ink
            chip.foregroundColor = DomTheme.onPrimary
            chip.font = .callout.weight(.semibold)
            result += chip
            rest = rest[match.range.upperBound...]
        }
        result += AttributedString(String(rest))
        return result
    }

    /// What VoiceOver reads: "hidden IBAN 1" for "[IBAN 1]".
    static func spoken(_ text: String) -> String {
        text.replacing(placeholder) { "hidden \($0.output.1) \($0.output.2)" }
    }
}
