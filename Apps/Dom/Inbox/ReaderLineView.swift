import DomCore
import SwiftUI

/// One quiet line under the Inbox greeting: what the Mac reader (or this iPhone) is doing, or why letters wait. No buttons;
/// the fix is on the Mac or in Settings. The words follow the household's choice, so only an Ollama household hears "Open Ollama".
struct ReaderLineView: View {
    let line: ReaderLine
    /// The household's chosen AI, `nil` before a choice.
    var household: ReaderKind?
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
        case .reading where reduceMotion, .readingOnThisIPhone where reduceMotion: Image(systemName: "hourglass")
        case .reading, .readingOnThisIPhone: ProgressView().controlSize(.small)
        case .paused, .off: Image(systemName: "pause.circle")
        case .quiet, .neverSeen: Image(systemName: "moon.zzz")
        default: Image(systemName: "exclamationmark.circle")
        }
    }

    private var isStuck: Bool { line.kind != .reading && line.kind != .readingOnThisIPhone }

    /// Ollama, or no choice yet: the Mac reads with Ollama as before.
    private var isOllama: Bool { household == nil || household == .ollama }

    private var words: String {
        let app = Flavor.current.appName
        let mac = line.isThisMac ? "this Mac" : (line.readerName ?? "your Mac")
        let there = line.isThisMac ? "here" : "there"
        switch line.kind {
        case .reading:
            return "Reading \(line.current ?? 1) of \(line.total ?? 1) on \(mac)"
        case .cannotReachModel where isOllama:
            return "\(app) can't reach the AI model on \(mac). Open Ollama \(there)."
        case .cannotReachModel where line.isThisMac:
            return "This Mac can't reach the AI right now. \(app) tries again in a moment."
        case .cannotReachModel:
            return "Waiting for \(mac). It can't reach the AI right now."
        case .chooseModel:
            return "No AI model is chosen on \(mac). Choose one in \(app) › Settings › Reading \(there)."
        case .modelNotInstalled where household?.isOnline == true:
            return "Some letters stay off the online AI and wait for an AI on \(mac). Set one up in Settings › Reading \(there)."
        case .modelNotInstalled where !isOllama:
            return "Nothing on \(mac) can read now. Set it up in Settings › Reading \(there)."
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
        case .readingOnThisIPhone:
            return "Reading on this iPhone…"
        case .phoneNeedsKey:
            return "\(household.map(Self.name) ?? "The chosen AI") needs your key on this iPhone. Add it in Settings › Reading."
        case .phoneCannotReachAI:
            return "Can't reach the AI right now. \(app) tries again in a moment."
        }
    }

    private static func name(_ kind: ReaderKind) -> String {
        switch kind {
        case .mistral: "Mistral"
        case .claude: "Claude"
        case .apple: "Apple's AI"
        case .builtIn, .ollama: "The chosen AI"
        }
    }
}
