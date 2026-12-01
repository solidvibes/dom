import DomSorting
import SwiftUI

struct SettingsView: View {
    @Bindable var model: SorterModel

    var body: some View {
        Form {
            Section {
                Text(model.activity.words)
                Button(model.isPaused ? "Resume sorting" : "Pause sorting") { model.togglePause() }
            }
            if Flavor.current == .test {
                Section {
                    Text("TEST: \(Flavor.current.appName)")
                        .font(.headline)
                    Text("Uses its own folder, the \"\(Flavor.current.toDoName)\" list and the \"\(Flavor.current.toDoName)\" calendar, never the real ones.")
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Picker("Model", selection: $model.model) {
                    Text("None chosen").tag(String?.none)
                    ForEach(modelChoices, id: \.self) { name in
                        Text(name).tag(String?.some(name))
                    }
                }
                if let chosen = model.model, LocalModel.isCloud(chosen) {
                    Text("\(chosen) runs on ollama.com, not on this Mac, so Dom Sorter doesn't use it. Choose a model that runs here.")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(model.ollamaReachable
                        ? "Models installed in Ollama on this Mac."
                        : "Can't reach Ollama. Open Ollama, then refresh.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Refresh") { Task { await model.refreshModels() } }
                        .accessibilityLabel("Refresh the list of models")
                }
                LabeledContent("Wait for an answer up to") {
                    HStack {
                        TextField("Seconds", value: timeout, format: .number)
                            .labelsHidden()
                            .frame(width: 70)
                            .multilineTextAlignment(.trailing)
                            .accessibilityLabel("Wait for an answer up to, in seconds")
                        Stepper("Seconds", value: timeout, in: SorterModel.timeoutRange, step: 30)
                            .labelsHidden()
                            .accessibilityLabel("Wait for an answer up to")
                            .accessibilityValue("\(Int(model.answerTimeout)) seconds")
                        Text("seconds")
                    }
                }
            }

            Section {
                LabeledContent("Dom folder") {
                    HStack {
                        Text(model.folder.path(percentEncoded: false))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                        Button("Choose…") { model.chooseFolder() }
                            .accessibilityLabel("Choose the Dom folder")
                    }
                }
                Toggle("Open at login", isOn: Binding(get: { model.openAtLogin }, set: { model.setOpenAtLogin($0) }))
                if model.openAtLoginNeedsApproval {
                    Text("Turn on \(Flavor.current.appName) in System Settings › General › Login Items.")
                        .foregroundStyle(.secondary)
                }
                if model.openAtLoginFailed {
                    Text("Couldn't change this. Try in System Settings › General › Login Items.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Access") {
                AccessRow(name: "Reminders", isOn: model.access.reminders, meaning: "To-dos go into the \(Flavor.current.toDoName) list.") {
                    model.openPrivacySettings(.reminders)
                }
                AccessRow(name: "Calendar", isOn: model.access.calendar, meaning: "Due dates go into the \(Flavor.current.toDoName) calendar.") {
                    model.openPrivacySettings(.calendars)
                }
            }

            Section {
                Button("Quit \(Flavor.current.appName)") { NSApplication.shared.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            model.refreshOpenAtLogin()
            await model.refreshModels()
        }
    }

    private var modelChoices: [String] {
        guard let chosen = model.model, !model.installedModels.contains(chosen) else { return model.installedModels }
        return [chosen] + model.installedModels
    }

    private var timeout: Binding<TimeInterval> {
        Binding(
            get: { model.answerTimeout },
            set: { model.answerTimeout = $0.clamped(to: SorterModel.timeoutRange) }
        )
    }
}

private struct AccessRow: View {
    let name: String
    let isOn: Bool
    let meaning: String
    let openSettings: () -> Void

    var body: some View {
        LabeledContent {
            Button("Open Privacy Settings…", action: openSettings)
                .accessibilityLabel("Open Privacy Settings for \(name)")
        } label: {
            Text("\(name): \(isOn ? "On" : "Off")")
            Text(isOn ? meaning : "Off, so nothing is added to \(name).")
        }
        .accessibilityElement(children: .contain)
    }
}
