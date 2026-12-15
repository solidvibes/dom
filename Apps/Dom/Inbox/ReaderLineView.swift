import DomCore
import SwiftUI

/// One quiet line under the Inbox greeting: what the Mac reader is doing, or why letters wait. No buttons; the fix is on the Mac.
struct ReaderLineView: View {
    let line: ReaderLine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            icon
                .accessibilityHidden(true)
            Text(words)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isStuck ? DomTheme.ink : DomTheme.muted)
        .accessibilityElement(children: .combine)
        .onChange(of: isStuck) { _, stuck in
            guard stuck else { return }
            var announcement = AttributedString(words)
            announcement.accessibilitySpeechAnnouncementPriority = .low
            AccessibilityNotification.Announcement(announcement).post()
        }
    }

    @ViewBuilder private var icon: some View {
        switch line.kind {
        case .reading where reduceMotion: Image(systemName: "hourglass")
        case .reading: ProgressView().controlSize(.small)
        case .paused, .off: Image(systemName: "pause.circle")
        case .quiet, .neverSeen: Image(systemName: "moon.zzz")
        default: Image(systemName: "exclamationmark.circle")
        }
    }

    private var isStuck: Bool { line.kind != .reading }

    private var words: String {
        let app = Flavor.current.appName
        let mac = line.isThisMac ? "this Mac" : (line.readerName ?? "your Mac")
        let there = line.isThisMac ? "here" : "there"
        switch line.kind {
        case .reading:
            return "Reading \(line.current ?? 1) of \(line.total ?? 1) on \(mac)"
        case .cannotReachModel:
            return "\(app) can't reach the AI model on \(mac). Open Ollama \(there)."
        case .chooseModel:
            return "No AI model is chosen on \(mac). Choose one in \(app) › Settings › Reading \(there)."
        case .modelNotInstalled:
            return "The chosen AI model isn't on \(mac) any more. Choose another in Settings › Reading \(there)."
        case .onlineModel:
            return "The chosen model runs online, so \(app) sends it nothing. Choose one that runs on \(mac)."
        case .needsKey:
            return "The chosen AI needs your key on \(mac). Add it in Settings \(there)."
        case .cannotOpenFolder:
            return "\(app) can't open your \(Flavor.current.folderName) folder on this Mac. Choose it again in Settings."
        case .paused:
            return "Reading is paused on \(mac). Resume it \(there)."
        case .off:
            return "Reading is off on \(mac). Turn it on in Settings › Reading \(there)."
        case .quiet:
            let since = line.since.map { DomFormat.time($0) } ?? "a while"
            return "\(mac) hasn't been seen since \(since). Open \(app) there to read new letters."
        case .neverSeen:
            return "No Mac reads your letters yet. Turn on reading in \(app) on your Mac."
        }
    }
}
