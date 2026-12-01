#if os(macOS)
import AppKit
import DomSorting
import SwiftUI

/// What reading on this Mac needs next. Ollama is looked for by asking 127.0.0.1 first; only when nothing answers is
/// the Ollama app looked for.
enum OllamaGuideState: Equatable {
    case checking
    /// Nothing answers and the Ollama app isn't on this Mac.
    case notInstalled
    /// Nothing answers, but the Ollama app is here.
    case notRunning
    /// Ollama runs and has models, but none is chosen (or the chosen one isn't installed here).
    case chooseModel
    /// Ollama runs with no model installed.
    case getModel
    case ready(model: String)
}

/// Reading with Ollama instead of the built-in model, in first run and Settings › Reading: one line for the state and
/// the one button that moves it on.
struct OllamaGuide: View {
    @Bindable var reader: ReaderModel
    @State private var confirmingDownload = false

    private var appName: String { Flavor.current.appName }
    private var recommended: String { LocalModel.recommended.displayName }
    private var size: String { LocalModel.recommended.bytes.formatted(.byteCount(style: .file)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch reader.guide {
            case .checking:
                Label {
                    Text("Looking for Ollama…")
                } icon: {
                    ProgressView().controlSize(.small)
                }
                .foregroundStyle(DomTheme.muted)
            case .notInstalled:
                hint("Already use Ollama, a free app that runs AI on this Mac? \(appName) can read with it instead. Open Ollama and \(appName) finds it on its own.")
                Button("Get Ollama") { reader.getOllama() }
                    .accessibilityHint("Opens ollama.com in your browser")
            case .notRunning:
                line("Ollama isn't running.")
                Button("Open Ollama") { reader.openOllama() }
            case .chooseModel:
                line("Choose a model.")
                modelPicker
                if let chosen = reader.model, LocalModel.isCloud(chosen) {
                    hint("\(chosen) runs on ollama.com, not on this Mac, so \(appName) doesn't use it. Choose a model that runs here.")
                }
            case .getModel:
                line("Get \(recommended) (\(size)). Ollama downloads it and keeps it on this Mac.")
                download
            case .ready(let model):
                line(reader.isReadingOn ? "Reading new letters on this Mac." : "Ready to read with \(model).")
                modelPicker
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            while !Task.isCancelled {
                await reader.refreshModels()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .confirmationDialog("Get \(recommended)?", isPresented: $confirmingDownload) {
            Button("Get \(recommended)") { reader.getRecommendedModel() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Ollama downloads \(recommended) (\(size)) and keeps it on this Mac. Your letters stay on this Mac.")
        }
    }

    @ViewBuilder
    private var download: some View {
        switch reader.download {
        case .idle:
            Button("Get \(recommended)…") { confirmingDownload = true }
        case .downloading(let done):
            if let done {
                ProgressView("Getting \(recommended)…", value: done)
                    .accessibilityValue(done.formatted(.percent.precision(.fractionLength(0))))
            } else {
                ProgressView("Getting \(recommended)…")
            }
        case .failed:
            line("Couldn't get \(recommended). Try again, or get it in Terminal:")
            HStack {
                Text(terminalLine)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                    .foregroundStyle(DomTheme.ink)
                Spacer()
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(terminalLine, forType: .string)
                }
                .accessibilityLabel("Copy \(terminalLine)")
            }
            Button("Try Again") { reader.getRecommendedModel() }
        }
    }

    private var terminalLine: String { "ollama pull \(LocalModel.recommended.name)" }

    private var modelPicker: some View {
        Picker("Model", selection: $reader.model) {
            Text("None chosen").tag(String?.none)
            ForEach(modelChoices, id: \.self) { name in
                Text(name).tag(String?.some(name))
            }
        }
    }

    private var modelChoices: [String] {
        guard let chosen = reader.model, !reader.installedModels.contains(chosen) else { return reader.installedModels }
        return [chosen] + reader.installedModels
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(DomTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(DomTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
