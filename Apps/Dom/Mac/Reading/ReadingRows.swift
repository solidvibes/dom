#if os(macOS)
import DomSorting
import SwiftUI

/// The switch for reading on this Mac. When another Mac reads, its words and Read Here Instead; while the old
/// Dom Sorter reads, only the words.
struct ReadingSwitch: View {
    @Bindable var reader: ReaderModel

    var body: some View {
        if reader.isReadingOn {
            Toggle(isOn: Binding(get: { true }, set: { if !$0 { reader.stopReading() } })) {
                Text("Read new letters on this Mac")
                Text(reader.activity.words)
            }
            .toggleStyle(.switch)
        } else {
            switch reader.verdict {
            case .thisMac, .noneNamed:
                Toggle("Read new letters on this Mac", isOn: Binding(get: { false }, set: { if $0 { reader.readHere() } }))
                    .toggleStyle(.switch)
            case .otherMac:
                Text(reader.stateWords)
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Read Here Instead") { reader.readHere() }
            case .oldSorter:
                Text(reader.stateWords)
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Reminders or Calendar, each asked on its own: where the reader puts to-dos, and where it puts dates. Without
/// `explains` the caption shows only when access is denied (Settings says it once for both).
struct ToDoAccessRow: View {
    let reader: ReaderModel
    let kind: AccessKind
    var explains = true
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        LabeledContent {
            switch reader.access(kind) {
            case .allowed:
                Label("Allowed", systemImage: "checkmark.circle")
                    .foregroundStyle(DomTheme.muted)
            case .ask:
                Button("Allow") { Task { await reader.allow(kind) } }
                    .accessibilityLabel("Allow \(kind.appName)")
            case .denied:
                Button("Open System Settings") { openURL(kind.settingsURL) }
                    .accessibilityLabel("Open System Settings for \(kind.appName)")
            }
        } label: {
            Text(kind.appName)
            if explains || reader.access(kind) == .denied {
                Text(caption)
            }
        }
        .task(id: scenePhase) { reader.refreshToDoAccess() }
    }

    private var caption: String {
        let name = Flavor.current.toDoName
        if reader.access(kind) == .denied {
            return "Not allowed. Turn on \(Flavor.current.appName) in System Settings › Privacy & Security › \(kind.appName)."
        }
        return kind == .reminders ? "To-dos go into the \(name) list." : "Dates go into the \(name) calendar."
    }
}

/// Open at login: off until the person turns it on.
struct OpenAtLoginRow: View {
    let loginItem: LoginItem
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Toggle(isOn: Binding(get: { loginItem.isOn }, set: { loginItem.set($0) })) {
            Text("Open at login")
            Text("\(Flavor.current.appName) waits in the menu bar and reads new letters.")
        }
        .toggleStyle(.switch)
        .disabled(!LoginItem.isAvailable)
        .task(id: scenePhase) { loginItem.refresh() }
        if !LoginItem.isAvailable {
            note("Open at login works only in the installed app.")
        } else if loginItem.needsApproval {
            note("Allow it in System Settings › General › Login Items.")
            Button("Open Login Items") { loginItem.openLoginItems() }
        } else if loginItem.failed {
            note("Couldn't change this. Try in System Settings › General › Login Items.")
            Button("Open Login Items") { loginItem.openLoginItems() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(DomTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// How long the reader waits for the model's answer to one letter.
struct AnswerTimeoutPicker: View {
    @Bindable var reader: ReaderModel

    private static let choices: [TimeInterval] = [60, 120, 300, 600, 1800, 3600]

    var body: some View {
        Picker("Wait for an answer", selection: $reader.answerTimeout) {
            ForEach(choices, id: \.self) { seconds in
                Text(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))).tag(seconds)
            }
        }
    }

    private var choices: [TimeInterval] {
        Self.choices.contains(reader.answerTimeout) ? Self.choices : (Self.choices + [reader.answerTimeout]).sorted()
    }
}
#endif
