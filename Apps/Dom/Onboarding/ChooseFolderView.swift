import SwiftUI
import UniformTypeIdentifiers

/// First open, or after Dom lost its folder: pick iCloud Drive › Documents › Dom once.
struct ChooseFolderView: View {
    @Environment(AppModel.self) private var model
    let problem: AppModel.FolderProblem?
    @State private var showsPicker = false

    private var folderName: String { Flavor.current.folderName }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                TestBadge()
                Image(systemName: "folder")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityHidden(true)
                Text("Choose your \(folderName) folder")
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Your letters live in iCloud Drive › Documents › \(folderName). Choose that folder once and \(Flavor.current.appName) remembers it.")
                    .font(.body)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.center)
                Text("No \(folderName) folder yet? Make a folder called \(folderName) in iCloud Drive › Documents and choose it.")
                    .font(.callout)
                    .foregroundStyle(DomTheme.muted)
                    .multilineTextAlignment(.center)
                if let problem {
                    Label {
                        Text(message(for: problem)).foregroundStyle(DomTheme.ink)
                    } icon: {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(DomTheme.error)
                    }
                    .font(.callout.weight(.medium))
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DomTheme.surface, in: .rect(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button("Choose Folder") { showsPicker = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                Button("Try with Sample Letters") { model.trySampleLetters() }
                    .buttonStyle(SecondaryButtonStyle(isMain: true))
                    .accessibilityHint("Opens made-up letters to look around. Your own folder isn't touched.")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: 520)
        }
        .background(DomTheme.paper)
        .fileImporter(isPresented: $showsPicker, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.choose(url) }
        }
    }

    private func message(for problem: AppModel.FolderProblem) -> String {
        switch problem {
        case .wrongFolder: "This isn't the \(folderName) folder. Choose iCloud Drive › Documents › \(folderName)."
        case .lost: "\(Flavor.current.appName) lost access to your folder. Choose it again."
        }
    }
}
