import DomCore
import SwiftUI

/// "Online AIs may read": every folder except the ones listed, and Me papers as its own switch. Shown while an online AI
/// is the household's choice. A folder on the list that isn't in the Dom folder is marked, never dropped.
struct OnlineFoldersView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let choice: ReadingChoice

    private var topFolders: [String] { model.library?.folderNames ?? [] }

    var body: some View {
        DomSection("Online AIs may read", footer: "Letters in these folders are read on your own devices instead.") {
            Text("All folders, except:")
                .foregroundStyle(DomTheme.muted)
                .frame(minHeight: 32, alignment: .leading)
            ForEach(choice.excludedFolders, id: \.self) { folder in
                rowWithButton {
                    DomRow(folder, detail: isTopFolder(folder) ? nil : "Not in your \(Flavor.current.folderName) folder", systemImage: "folder")
                    Button {
                        model.readingChoice.include(folder)
                    } label: {
                        Text("Remove")
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(DomTheme.ink)
                    .accessibilityLabel("Remove \(folder)")
                    .accessibilityHint("Online AIs may read it again")
                }
            }
            Toggle(isOn: Binding(get: { choice.mePapersExcluded }, set: { model.readingChoice.excludeMePapers($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Me papers")
                        .foregroundStyle(DomTheme.ink)
                    Text("Passports, ID cards, residence permits and other papers about you, wherever they are.")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DomTheme.muted)
                }
            }
            .toggleStyle(.switch)
            .frame(minHeight: 44)
            Menu {
                ForEach(addable, id: \.self) { folder in
                    Button(folder) { model.readingChoice.exclude(folder) }
                }
            } label: {
                Label("Add a Folder", systemImage: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .disabled(addable.isEmpty)
            .accessibilityHint("Online AIs won't read the folder you pick")
        }
    }

    private var addable: [String] {
        topFolders.filter { folder in !choice.excludedFolders.contains { $0.caseInsensitiveCompare(folder) == .orderedSame } }
    }

    /// The button moves under the row at accessibility text sizes, so neither breaks inside a word.
    private func rowWithButton(@ViewBuilder _ content: () -> some View) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout(content)
    }

    private func isTopFolder(_ name: String) -> Bool {
        topFolders.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
    }
}
