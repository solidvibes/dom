#if os(iOS)
import DomCore
import DomSorting
import SwiftUI

/// The scanner, then "Letter 4 saved · 2 pages" with Next letter and Done, in one full-screen cover.
struct ScanFlowView: View {
    @Environment(AppModel.self) private var model
    let session: ScanSession

    var body: some View {
        Group {
            if session.step == .scanning {
                ScannerView(
                    onFinish: { scan in
                        guard let folder = model.folder else { return session.failed() }
                        Task {
                            await session.save(scan, into: folder, claim: model.readClaim)
                            await model.refresh()
                        }
                    },
                    onCancel: session.end,
                    onFail: session.failed
                )
                .ignoresSafeArea()
            } else {
                LetterSavedView(session: session)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: session.letters)
        .sensoryFeedback(.warning, trigger: session.step) { _, step in step == .failed }
    }
}

/// Dom's own screen after each letter: Apple's scanner screen can't show the batch count. When this iPhone reads the
/// letter itself, what Dom read shows here to check and correct before the next letter.
struct LetterSavedView: View {
    @Environment(AppModel.self) private var model
    let session: ScanSession

    var body: some View {
        VStack(spacing: 24) {
            ViewThatFits(in: .vertical) {
                message.frame(maxHeight: .infinity)
                ScrollView { message }
            }
            buttons
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(DomTheme.paper)
    }

    @ViewBuilder
    private var message: some View {
        switch session.step {
        case .saved(let pages):
            VStack(spacing: 24) {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(DomTheme.success)
                        .accessibilityHidden(true)
                    Text("Letter \(session.letters) saved")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(DomTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(DomFormat.pages(pages)) · in Inbox")
                        .font(.body)
                        .foregroundStyle(DomTheme.muted)
                }
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
                reading
            }
        case .failed:
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 56))
                    .foregroundStyle(DomTheme.error)
                    .accessibilityHidden(true)
                Text("This letter wasn't saved")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Scan it again. If it keeps failing, check that iCloud Drive has space.")
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
        default:
            VStack(spacing: 12) {
                ProgressView()
                    .controlSize(.large)
                Text("Saving letter…")
                    .font(.headline)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// Under "Letter saved": the hourglass while this iPhone reads it, then what Dom read; "Your Mac reads it." when it won't.
    @ViewBuilder
    private var reading: some View {
        if let id = session.savedID, model.phoneReader.canRead {
            if let item = model.library?.item(for: id), let details = item.details, details.state == .ready || details.state == .filed {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "What Dom read")
                    ReadFieldRows(item: item, details: details)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
                }
                .frame(maxWidth: DomTheme.readableWidth)
            } else if let item = model.library?.item(for: id), item.details?.state == .needsLook {
                Text("Dom couldn't read this one. Open it in Inbox to check.")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.center)
            } else {
                Label {
                    Text("Reading with \(model.readingChoice.choice?.reader?.name ?? "your AI")…")
                } icon: {
                    Image(systemName: "hourglass")
                }
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
                .accessibilityIdentifier("saved-reading")
            }
        } else {
            Text("Your Mac reads it.")
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
        }
    }

    private var buttons: some View {
        VStack(spacing: 8) {
            Button(session.step == .failed ? "Scan again" : "Next letter", action: session.nextLetter)
                .buttonStyle(PrimaryButtonStyle())
            Button("Done", action: session.end)
                .font(.headline)
                .foregroundStyle(DomTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(.rect)
        }
        .disabled(session.step == .saving)
    }
}
#endif
