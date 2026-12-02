import SwiftUI
import UniformTypeIdentifiers

/// First open, or after Dom lost its folder: iCloud Drive › Documents is where Dom makes its folder, but any folder works.
struct ChooseFolderView: View {
    @Environment(AppModel.self) private var model
    let problem: AppModel.FolderProblem?
    @State private var showsPicker = false

    private var folderName: String { Flavor.current.folderName }
    private var appName: String { Flavor.current.appName }

    var body: some View {
        OnboardingPage(symbol: "folder", title: "Where your documents live") {
            VStack(spacing: 20) {
                OnboardingText(
                    text: "\(appName) keeps everything in one folder, as plain PDFs you can open without \(appName). Choose Documents in iCloud Drive and \(appName) makes its folder there, or choose any other folder."
                )
                VStack(alignment: .leading, spacing: 6) {
                    Label("iCloud Drive › Documents › \(folderName)", systemImage: "folder")
                        .font(.headline)
                        .foregroundStyle(DomTheme.ink)
                    Text("Inbox, Car, Apartment, Health, Bank & Tax, Work, Other")
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
                .accessibilityElement(children: .combine)
                if let problem {
                    Label {
                        Text(message(for: problem)).foregroundStyle(DomTheme.ink)
                    } icon: {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(DomTheme.error)
                    }
                    .font(.callout.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } actions: {
            Button("Choose Folder") { showsPicker = true }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            Button("Try with Sample Letters") { model.trySampleLetters() }
                .buttonStyle(SecondaryButtonStyle(isMain: true))
                .accessibilityHint("Opens made-up letters to look around. Your own folder isn't touched.")
        }
        .fileImporter(isPresented: $showsPicker, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.choose(url) }
        }
        .onChange(of: problem) { _, problem in
            if let problem { AccessibilityNotification.Announcement(message(for: problem)).post() }
        }
    }

    private func message(for problem: AppModel.FolderProblem) -> String {
        switch problem {
        case .wrongFolder:
            Flavor.current.isTest
                ? "That is the real Dom folder. Choose another folder."
                : "That folder belongs to Dom Test. Choose another folder."
        case .cantUse: "\(appName) couldn't make its folder there. Choose another folder."
        case .notInICloud: "That folder is only on this iPhone, so your Mac can't read it. Choose a folder in iCloud Drive."
        case .lost: "\(appName) lost access to your folder. Choose it again."
        }
    }
}
