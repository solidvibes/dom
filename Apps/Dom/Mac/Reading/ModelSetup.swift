#if os(macOS)
import DomSorting
import SwiftUI

/// The model part of first run and Settings › Reading (owner, 2026-12-02): one Model menu with every model that can
/// read now, Ollama's and the built-in one; with nothing to read with, Get model and the Ollama guide. A pick is the
/// household's choice (`reading.json`).
struct ModelSetup: View {
    @Bindable var reader: ReaderModel

    private var appName: String { Flavor.current.appName }

    var body: some View {
        if reader.available.isEmpty {
            if reader.offersDownload || reader.builtInDownload != .idle {
                BuiltInModelRow(reader: reader)
                Divider()
            }
            OllamaGuide(reader: reader)
        } else {
            Picker("Model", selection: choice) {
                if reader.available.contains(.ollama) {
                    ForEach(ollamaModels, id: \.self) { name in
                        Text("\(name) (Ollama)").tag(ModelChoice?.some(.ollama(name)))
                    }
                }
                if let builtIn = reader.readingBuiltIn {
                    Text("\(builtIn.displayName) (built into \(appName))").tag(ModelChoice?.some(.builtIn))
                }
            }
            .task {
                while !Task.isCancelled {
                    await reader.refreshModels()
                    try? await Task.sleep(for: .seconds(3))
                }
            }
            if reader.builtInReady {
                BuiltInModelRow(reader: reader)
            }
        }
    }

    private var ollamaModels: [String] {
        reader.installedModels.filter { !LocalModel.isCloud($0) }
    }

    private var choice: Binding<ModelChoice?> {
        Binding {
            switch reader.source {
            case .ollama: reader.ollamaInUse.map { .ollama($0) }
            case .builtIn: .builtIn
            case nil: nil
            }
        } set: { choice in
            switch choice {
            case .ollama(let name):
                reader.read(with: .ollama, ollamaModel: name)
            case .builtIn:
                reader.read(with: .builtIn)
            case nil:
                break
            }
        }
    }
}

private enum ModelChoice: Hashable {
    case ollama(String)
    case builtIn
}

/// Get model: names the model and its size, asks, downloads with progress (can be cancelled), and can remove it again.
struct BuiltInModelRow: View {
    let reader: ReaderModel
    @State private var confirmingDownload = false
    @State private var confirmingRemove = false

    private var name: String { reader.builtIn.displayName }
    private var size: String { reader.builtIn.bytes.formatted(.byteCount(style: .file)) }
    private var appName: String { Flavor.current.appName }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if reader.ownModelReady {
                LabeledContent("\(name) is on this Mac (\(size))") {
                    Button("Remove…") { confirmingRemove = true }
                        .accessibilityLabel("Remove \(name)")
                }
                if let fallback = reader.fallbackWords {
                    line(fallback)
                }
            } else {
                switch reader.builtInDownload {
                case .idle:
                    line("Get \(name), a free AI model, to read letters inside \(appName). It runs on this Mac, so your letters never leave it.")
                    Button("Get \(name)…") { confirmingDownload = true }
                case .downloading(let done):
                    Group {
                        if let done {
                            ProgressView("Getting \(name)…", value: done)
                                .accessibilityValue(done.formatted(.percent.precision(.fractionLength(0))))
                        } else {
                            ProgressView("Getting \(name)…")
                        }
                    }
                    Button("Cancel") { reader.cancelBuiltInDownload() }
                        .accessibilityLabel("Cancel getting \(name)")
                case .failed:
                    line("Couldn't get \(name). Check the internet connection and try again.")
                    Button("Try Again") { reader.getBuiltInModel() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog("Get \(name)?", isPresented: $confirmingDownload) {
            Button("Download \(size)") { reader.getBuiltInModel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(appName) downloads \(name) (\(size)) from Hugging Face and keeps it on this Mac. Only the model comes down; your letters stay on this Mac.")
        }
        .confirmationDialog("Remove \(name)?", isPresented: $confirmingRemove) {
            Button("Remove", role: .destructive) { reader.removeBuiltInModel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This frees \(size). You can get it again at any time.")
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
