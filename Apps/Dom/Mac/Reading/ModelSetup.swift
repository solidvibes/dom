#if os(macOS)
import DomSorting
import SwiftUI

/// The model part of first run and Settings › Reading (owner, 2026-12-01): what reads now and a choice of the other
/// while it can; with nothing to read with, Get model and the Ollama guide.
struct ModelSetup: View {
    @Bindable var reader: ReaderModel

    private var appName: String { Flavor.current.appName }

    var body: some View {
        if !reader.available.isEmpty {
            Picker("Read with", selection: Binding(get: { reader.source }, set: { reader.preferredSource = $0 })) {
                ForEach(reader.available, id: \.self) { source in
                    Text(label(source)).tag(ReadingSource?.some(source))
                }
            }
        }
        if reader.source == .ollama {
            OllamaGuide(reader: reader)
        }
        if reader.builtInReady || reader.offersDownload || reader.builtInDownload != .idle {
            BuiltInModelRow(reader: reader)
        }
        if reader.source == nil {
            Divider()
            OllamaGuide(reader: reader)
        }
    }

    private func label(_ source: ReadingSource) -> String {
        switch source {
        case .ollama: "Ollama · \(reader.ollamaInUse ?? "")"
        case .builtIn: "\(reader.builtIn.displayName), built into \(appName)"
        }
    }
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
            if reader.builtInReady {
                if reader.source == .builtIn {
                    line(reader.isReadingOn ? "Reading with \(name), built into \(appName)." : "Ready to read with \(name), built into \(appName).")
                } else {
                    line("\(name) is on this Mac, built into \(appName).")
                }
                Button("Remove Model…") { confirmingRemove = true }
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
