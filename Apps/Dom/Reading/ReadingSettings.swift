import DomCore
import SwiftUI
#if os(macOS)
import DomSorting
#endif

/// Settings › Reading on the Mac (its tab) and the iPhone (a part of the sheet): every AI that can read, always, each
/// with its state; the household's choice in Dom blue; keys; and the folders online AIs may read while one is chosen.
/// The key page is presented by the screen around it (`keyFor`): a sheet from inside a list section closes Settings.
struct ReadingSettings: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Binding var keyFor: KeyRequest?
    @State private var removing: KeyRequest?

    private var readingChoice: ReadingChoiceModel { model.readingChoice }
    private var chosen: ReaderKind? { readingChoice.choice?.reader }
    private var chosenOnline: ReaderKind? { chosen.flatMap { Self.isOnline($0) ? $0 : nil } }

    var body: some View {
        aiList
        keys
        if chosenOnline != nil {
            OnlineFoldersView(choice: readingChoice.choice ?? ReadingChoice())
        }
        #if os(macOS)
        macReading
        macAccess
        #else
        yourMac
        #endif
    }

    static func isOnline(_ kind: ReaderKind) -> Bool { kind == .mistral || kind == .claude }

    static func name(_ kind: ReaderKind) -> String {
        switch kind {
        case .builtIn: "Dom's own AI"
        case .apple: "Apple's AI"
        case .ollama: "Ollama"
        case .mistral: "Mistral"
        case .claude: "Claude"
        }
    }

    // MARK: Which AI reads

    private var aiList: some View {
        DomSection(listTitle) {
            #if os(macOS)
            MacAIRows(reader: model.reading, chosen: chosen)
            onlineRow(.mistral)
            onlineRow(.claude)
            #else
            onlineRow(.mistral)
            onlineRow(.claude)
            appleRow
            macRow
            #endif
            noKeyRow
        } footer: {
            #if os(iOS)
            Text("The same choice on your Mac. Change it here or there.")
            #else
            Text("One choice for everyone who uses this \(Flavor.current.folderName) folder, on every device.")
            #endif
        }
        .confirmationDialog(
            "Remove your \(removing.map { Self.name($0.provider) } ?? "") key?",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible, presenting: removing
        ) { request in
            Button("Remove Key", role: .destructive) { readingChoice.removeKey(for: request.provider) }
        } message: { request in
            Text(removeMessage(request.provider))
        }
    }

    private var listTitle: String {
        #if os(macOS)
        "Which AI reads your letters"
        #else
        "Reading"
        #endif
    }

    private var device: String {
        #if os(macOS)
        "this Mac"
        #else
        "this iPhone"
        #endif
    }

    /// An online AI not chosen yet opens its key page first, so what leaves is seen before any text does.
    private func onlineRow(_ kind: ReaderKind) -> some View {
        let hasKey = readingChoice.keyState(kind) != .none
        return OptionRow(
            title: Self.name(kind), detail: onlineDetail(kind, hasKey: hasKey),
            tag: hasKey ? Chip(text: "Key added", style: .good) : Chip(text: "Needs your key", style: .attention),
            isSelected: chosen == kind
        ) {
            if chosen != kind { keyFor = KeyRequest(provider: kind) }
        }
    }

    private func onlineDetail(_ kind: ReaderKind, hasKey: Bool) -> String {
        if kind == .claude && hasKey { return "Online. Uses your Claude key, the same as Explain letters." }
        return kind == .mistral ? "Online, EU company. Only the letter's text goes out." : "Online. Only the letter's text goes out."
    }

    /// The online AI is the household's choice, but this device has no key for it.
    @ViewBuilder
    private var noKeyRow: some View {
        if let online = chosenOnline, readingChoice.keyState(online) == .none {
            VStack(alignment: .leading, spacing: 8) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Self.name(online)) is chosen · no key on \(device)")
                            .foregroundStyle(DomTheme.ink)
                        Text(noKeyDetail)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DomTheme.muted)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(DomTheme.error)
                }
                .accessibilityElement(children: .combine)
                Button("Add Key…") { keyFor = KeyRequest(provider: online) }
                    .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                    .accessibilityLabel("Add Key, your \(Self.name(online)) key")
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var noKeyDetail: String {
        #if os(macOS)
        "Letters here are read with \(model.reading.localModel.map(ReaderModel.displayName(of:)) ?? "Dom's own AI, once it is on this Mac")."
        #else
        "Your Mac reads the letters you scan here."
        #endif
    }

    // MARK: Keys

    @ViewBuilder
    private var keys: some View {
        let saved = [ReaderKind.mistral, .claude].filter { readingChoice.keyState($0) != .none }
        if !saved.isEmpty {
            DomSection("Your keys", footer: "Kept in your iCloud Keychain, never in a file. Remove a key to stop reading online with it.") {
                ForEach(saved, id: \.self) { kind in
                    rowWithButton {
                        DomRow("\(Self.name(kind)) key", value: readingChoice.keyState(kind) == .locked ? "Locked" : "Saved")
                        Button(role: .destructive) {
                            removing = KeyRequest(provider: kind)
                        } label: {
                            Text("Remove…")
                                .frame(minHeight: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove your \(Self.name(kind)) key")
                    }
                }
            }
        }
    }

    /// The button moves under the row at accessibility text sizes, so neither breaks inside a word.
    private func rowWithButton(@ViewBuilder _ content: () -> some View) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout(content)
    }

    private func removeMessage(_ kind: ReaderKind) -> String {
        let removed = "It's removed from all your devices. You can paste it again any time."
        guard chosen == kind else { return removed }
        return "\(removed) Online reading with \(Self.name(kind)) stops; \(readingChoice.apple == .ready ? "Apple's AI" : "Dom's own AI") reads instead."
    }

    #if os(iOS)

    // MARK: iPhone

    private var appleRow: some View {
        OptionRow(
            title: "Apple's AI", detail: "On this iPhone, built in.", tag: AppleChip.make(readingChoice.apple, device: "iPhone"),
            isSelected: chosen == .apple
        ) {
            readingChoice.choose(.apple)
        }
        .disabled(readingChoice.apple == .notOnThisDevice)
    }

    /// Dom's own AI or Ollama: the Mac reads, and the iPhone shows its first guess as today.
    private var macRow: some View {
        let macReader = readingChoice.choice?.macReader ?? (chosen == .ollama ? .ollama : .builtIn)
        let mac = model.heartbeat.map { $0.readerName ?? $0.hostName } ?? "your Mac"
        return OptionRow(
            title: "Your Mac", detail: "\(Self.name(macReader)) on \(mac)", isSelected: chosen == .builtIn || chosen == .ollama
        ) {
            readingChoice.choose(macReader)
        }
    }

    /// What the Mac that reads last said, read only.
    private var yourMac: some View {
        DomSection("Your Mac") {
            DomRow("Status", value: status)
            if let heartbeat = model.heartbeat {
                DomRow("Last letter", value: heartbeat.lastReadAt.map { DomFormat.time($0) } ?? "None yet")
                DomRow("AI model", value: heartbeat.model ?? "Not known yet")
                DomRow("AI model answers", value: modelAnswers)
                DomRow("Mac", value: heartbeat.hostName)
            }
        }
    }

    private var status: String {
        switch model.reader {
        case .on: "Running"
        case .off(let since): "Off since \(DomFormat.time(since))"
        case .neverSeen: "Not seen yet"
        }
    }

    private var modelAnswers: String {
        switch ModelAnswers.make(heartbeat: model.heartbeat, now: .now) {
        case .yes: "Yes"
        case .no(.cannotReachModel): "No: can't reach the AI"
        case .no(.chooseModel): "No: no model chosen"
        case .no(.modelNotInstalled): "No: model not installed"
        case .no(.onlineModel): "No: runs online"
        case .no(.needsKey): "No: needs your key"
        case .no, .notKnown: "Not known"
        }
    }

    #else

    // MARK: Mac

    /// The switch, the wait for an answer, and who reads.
    private var macReading: some View {
        DomSection(footer: "Only one Mac reads your letters. Letters wait in Inbox until it does.") {
            ReadingSwitch(reader: model.reading)
            AnswerTimeoutPicker(reader: model.reading)
        }
    }

    private var macAccess: some View {
        DomSection("\(Flavor.current.appName) can use", footer: "To-dos and dates go into the \(Flavor.current.toDoName) list and calendar.") {
            ToDoAccessRow(reader: model.reading, kind: .reminders, explains: false)
            ToDoAccessRow(reader: model.reading, kind: .calendar, explains: false)
        }
    }

    #endif
}

/// Which key page to show, or which key to remove.
struct KeyRequest: Identifiable {
    let provider: ReaderKind
    var id: String { provider.rawValue }
}

/// Apple's AI on this device, as a state chip.
enum AppleChip {
    static func make(_ apple: AppleAvailability, device: String) -> Chip {
        switch apple {
        case .ready: Chip(text: "Ready", style: .good)
        case .turnOnAppleIntelligence: Chip(text: "Turn on Apple Intelligence", style: .attention)
        case .notOnThisDevice: Chip(text: "Not on this \(device)")
        case .gettingReady: Chip(text: "Getting ready", style: .busy)
        }
    }
}

#if os(macOS)

/// The Mac's own AIs: Dom's own AI with its download, Apple's AI, Ollama with its model.
private struct MacAIRows: View {
    @Environment(AppModel.self) private var model
    @Bindable var reader: ReaderModel
    let chosen: ReaderKind?
    @State private var confirmingDownload = false
    @State private var confirmingRemove = false
    @State private var confirmingOllamaModel = false

    private var builtIn: BuiltInModel { reader.builtIn }
    private var size: String { builtIn.bytes.formatted(.byteCount(style: .file)) }

    var body: some View {
        OptionRow(
            title: "Dom's own AI · \(builtIn.displayName)", detail: builtInDetail, tag: builtInChip, isSelected: chosen == .builtIn
        ) {
            model.readingChoice.choose(.builtIn)
        }
        builtInAction
        OptionRow(
            title: "Apple's AI", detail: "On this Mac, built in. Simpler readings.",
            tag: AppleChip.make(model.readingChoice.apple, device: "Mac"), isSelected: chosen == .apple
        ) {
            model.readingChoice.choose(.apple)
        }
        .disabled(model.readingChoice.apple == .notOnThisDevice)
        OptionRow(title: "Ollama", detail: ollamaDetail, tag: ollamaChip, isSelected: chosen == .ollama) {
            model.readingChoice.chooseOllama(reader.ollamaInUse ?? reader.model)
        }
        .task {
            while !Task.isCancelled {
                await reader.refreshModels()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        ollamaAction
    }

    // MARK: Dom's own AI

    private var builtInDetail: String {
        if let fallback = reader.fallbackWords { return fallback }
        if reader.ownModelReady { return "On this Mac. \(size) on disk. Nothing leaves your Mac." }
        if reader.qwen3Ready { return "On this Mac. Qwen3 4B reads until \(builtIn.displayName) is downloaded." }
        return "On this Mac. Nothing leaves your Mac. One download, \(size)."
    }

    private var builtInChip: Chip {
        switch reader.builtInDownload {
        case .downloading(let done?): Chip(text: "Downloading \(done.formatted(.percent.precision(.fractionLength(0))))", style: .busy)
        case .downloading(nil): Chip(text: "Downloading", style: .busy)
        case .failed: Chip(text: "Download failed", style: .attention)
        case .idle: reader.builtInReady ? Chip(text: "Ready", style: .good) : Chip(text: "Not downloaded")
        }
    }

    @ViewBuilder
    private var builtInAction: some View {
        Group {
            if reader.ownModelReady {
                Button("Remove \(builtIn.displayName)…") { confirmingRemove = true }
            } else {
                switch reader.builtInDownload {
                case .idle:
                    Button("Download \(builtIn.displayName) (\(size))…") { confirmingDownload = true }
                case .downloading:
                    Button("Cancel Download") { reader.cancelBuiltInDownload() }
                        .accessibilityLabel("Cancel getting \(builtIn.displayName)")
                case .failed:
                    Button("Try Again") { reader.getBuiltInModel() }
                        .accessibilityLabel("Try getting \(builtIn.displayName) again")
                }
            }
        }
        .confirmationDialog("Get \(builtIn.displayName)?", isPresented: $confirmingDownload) {
            Button("Download \(size)") { reader.getBuiltInModel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(Flavor.current.appName) downloads \(builtIn.displayName) (\(size)) from Hugging Face and keeps it on this Mac. Only the model comes down; your letters stay on this Mac. Meanwhile Apple's AI reads, when it is on.")
        }
        .confirmationDialog("Remove \(builtIn.displayName)?", isPresented: $confirmingRemove) {
            Button("Remove", role: .destructive) { reader.removeBuiltInModel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This frees \(size). You can get it again at any time.")
        }
    }

    // MARK: Ollama

    private var ollamaDetail: String {
        switch reader.guide {
        case .ready(let name): "\(name) · on this Mac"
        case .notInstalled: "A free app that runs AI on this Mac."
        default: "On this Mac."
        }
    }

    private var ollamaChip: Chip {
        switch reader.guide {
        case .checking: Chip(text: "Looking", style: .busy)
        case .notInstalled: Chip(text: "Not on this Mac")
        case .notRunning: Chip(text: "Not running", style: .attention)
        case .chooseModel: Chip(text: "Choose a model", style: .attention)
        case .getModel:
            reader.download.isDownloading ? Chip(text: "Getting a model", style: .busy) : Chip(text: "No model", style: .attention)
        case .ready: Chip(text: "Running", style: .good)
        }
    }

    @ViewBuilder
    private var ollamaAction: some View {
        switch reader.guide {
        case .checking:
            EmptyView()
        case .notInstalled:
            Button("Get Ollama") { reader.getOllama() }
                .accessibilityHint("Opens ollama.com in your browser")
        case .notRunning:
            Button("Open Ollama") { reader.openOllama() }
        case .chooseModel, .ready:
            if localModels.count > 1 || reader.guide == .chooseModel {
                Picker("Ollama model", selection: ollamaModel) {
                    if reader.ollamaInUse == nil {
                        Text("None chosen").tag(String?.none)
                    }
                    ForEach(localModels, id: \.self) { Text($0).tag(String?.some($0)) }
                }
            }
        case .getModel:
            switch reader.download {
            case .idle:
                Button("Get \(LocalModel.recommended.displayName)…") { confirmingOllamaModel = true }
                    .confirmationDialog("Get \(LocalModel.recommended.displayName)?", isPresented: $confirmingOllamaModel) {
                        Button("Get \(LocalModel.recommended.displayName)") { reader.getRecommendedModel() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Ollama downloads \(LocalModel.recommended.displayName) (\(LocalModel.recommended.bytes.formatted(.byteCount(style: .file)))) and keeps it on this Mac. Your letters stay on this Mac.")
                    }
            case .downloading(let done):
                ProgressView("Getting \(LocalModel.recommended.displayName)…", value: done ?? 0)
                    .accessibilityValue((done ?? 0).formatted(.percent.precision(.fractionLength(0))))
            case .failed:
                Button("Try Again") { reader.getRecommendedModel() }
                    .accessibilityLabel("Try getting \(LocalModel.recommended.displayName) again")
            }
        }
    }

    private var localModels: [String] { reader.installedModels.filter { !LocalModel.isCloud($0) } }

    private var ollamaModel: Binding<String?> {
        Binding {
            reader.ollamaInUse
        } set: { name in
            if let name { model.readingChoice.chooseOllama(name) }
        }
    }
}

#endif
