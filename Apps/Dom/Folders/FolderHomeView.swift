import DomCore
import SwiftUI

/// "VW Golf" over "K-AB 1234" muted, and the subfolder ("Work › Norvik GmbH") when the letters sit in one that isn't a topic.
struct FactGroupHeading: View {
    @ScaledMetric(relativeTo: .headline) private var tracking: CGFloat = -0.2
    let group: FolderHome.Group

    var body: some View {
        let parts = group.title.components(separatedBy: " · ")
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(parts[0])
                    .font(.headline)
                    .tracking(tracking)
                    .foregroundStyle(DomTheme.ink)
                if parts.count > 1 {
                    Text(parts.dropFirst().joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(DomTheme.muted)
                }
            }
            if let subfolder = group.subfolder {
                Text(subfolder)
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// "Coming up": the next deadline of each current letter, soonest first; a row opens its letter.
struct ComingUpCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let items: [FolderHome.ComingUp]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(title: "Coming up", count: items.count)
                .padding(.bottom, 8)
            ForEach(items) { item in
                if item.id != items.first?.id {
                    DomTheme.line.frame(height: 1)
                }
                row(item)
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coming-up")
    }

    private func row(_ item: FolderHome.ComingUp) -> some View {
        let date = DomFormat.day(item.deadline.day, withYear: true)
        return Button {
            model.navigation.show(.document(item.id))
        } label: {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 2) { words(item, date) }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) { words(item, date) }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.deadline.title), \(date)")
        .accessibilityHint("Opens the letter.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("coming-up-row")
    }

    @ViewBuilder
    private func words(_ item: FolderHome.ComingUp, _ date: String) -> some View {
        Text(item.deadline.title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(DomTheme.ink)
            .multilineTextAlignment(.leading)
        Spacer(minLength: 8)
        Text(date)
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(DomTheme.muted)
    }
}

enum FolderHomeEmptyWords {
    static let title = "Nothing to keep track of yet"
    static let message = "Insurance cards, contracts and check-ups you file here show up on this page."
}

/// Read folder again; off while the folder is still being read again.
struct ReadFolderAgainButton: View {
    let home: FolderHome
    @Binding var isAsking: Bool

    var body: some View {
        Button("Read folder again", systemImage: "arrow.clockwise") {
            isAsking = true
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(home.readingAgain > 0)
        .accessibilityHint("\(Flavor.current.appName) reads every letter here again for facts.")
        .accessibilityIdentifier("read-folder-again")
    }
}

/// "Reading Car again: 9 letters left." with a small spinner, or that Dom Sorter hasn't been seen.
struct ReadingAgainLine: View {
    @Environment(AppModel.self) private var model
    let home: FolderHome

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            switch model.reader {
            case .on:
                ProgressView().controlSize(.small)
                Text(onWords)
            case .off(let since):
                Image(systemName: "moon.zzz").accessibilityHidden(true)
                Text(ReadAgainStatus.sorterAway(since: since).text(appName: Flavor.current.appName, now: .now))
            case .neverSeen:
                Image(systemName: "moon.zzz").accessibilityHidden(true)
                Text(ReadAgainStatus.sorterAway(since: nil).text(appName: Flavor.current.appName, now: .now))
            }
        }
        .font(.subheadline)
        .foregroundStyle(DomTheme.ink)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reading-again")
    }

    private var onWords: String {
        let name = FolderPath(path: home.path)?.name ?? home.path
        let left = home.readingAgain == 1 ? "1 letter" : "\(home.readingAgain) letters"
        return "Reading \(name) again: \(left) left."
    }
}

extension View {
    /// "Read 14 letters again?": asked once, since it keeps the Mac busy.
    func readFolderAgainAlert(_ home: FolderHome, isPresented: Binding<Bool>, model: AppModel) -> some View {
        let count = home.lettersToReadAgain.count
        let name = FolderPath(path: home.path)?.name ?? home.path
        return alert(count == 1 ? "Read 1 letter again?" : "Read \(count) letters again?", isPresented: isPresented) {
            Button(count == 1 ? "Read 1 Letter Again" : "Read \(count) Letters Again") {
                Task { await model.details.readFolderAgain(home.path) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(Flavor.current.appName) on your Mac reads each letter in \(name) again for facts and adds reminders for deadlines it finds. Names, folders and to-dos stay as they are.")
        }
    }
}

#if os(iOS)
/// The folder home as rows of the folder screen's list, under an old folder's tidy-up card and above the subfolders.
/// Without anything to show it is a compact card, but only when the folder has letters.
struct FolderHomeRows: View {
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let home: FolderHome
    let hasLetters: Bool
    @Binding var isAskingReadAgain: Bool

    var body: some View {
        Group {
            if home.readingAgain > 0 {
                ReadingAgainLine(home: home)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .plainRow()
            }
            if home.isEmpty {
                if hasLetters {
                    VStack(alignment: .leading, spacing: 4) {
                        Label {
                            Text(FolderHomeEmptyWords.title).font(.headline).foregroundStyle(DomTheme.ink)
                        } icon: {
                            Image(systemName: "tray").foregroundStyle(DomTheme.ink).accessibilityHidden(true)
                        }
                        Text(FolderHomeEmptyWords.message)
                            .font(.subheadline)
                            .foregroundStyle(DomTheme.muted)
                    }
                    .padding(padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("folder-home-empty")
                    .cardRow()
                }
            } else {
                if !home.toCheck.isEmpty {
                    ReplacementsToCheck(items: home.toCheck).cardRow()
                }
                ForEach(home.groups) { group in
                    FactGroupHeading(group: group)
                        .padding(.top, 12)
                        .plainRow()
                    ForEach(group.tiles) { FactTile(tile: $0).cardRow() }
                }
                if !home.comingUp.isEmpty {
                    ComingUpCard(items: home.comingUp).padding(.top, 12).cardRow()
                }
            }
            if !home.lettersToReadAgain.isEmpty {
                ReadFolderAgainButton(home: home, isAsking: $isAskingReadAgain).cardRow()
            }
        }
    }
}

private extension View {
    func plainRow() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
#endif

#if os(macOS)
/// The folder home on the Mac's right side while no letter is picked: what you have now, from the folder's letters.
/// Tiles sit in two columns, one at accessibility text sizes.
struct FolderHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var tracking: CGFloat = -0.4
    let path: String

    @State private var isAskingReadAgain = false

    var body: some View {
        let home = model.folderHome(path)
        Group {
            if home.isEmpty {
                ContentUnavailableView {
                    Label(FolderHomeEmptyWords.title, systemImage: "tray")
                } description: {
                    Text(FolderHomeEmptyWords.message)
                } actions: {
                    if home.readingAgain > 0 {
                        ReadingAgainLine(home: home)
                    }
                    if !home.lettersToReadAgain.isEmpty {
                        ReadFolderAgainButton(home: home, isAsking: $isAskingReadAgain)
                    }
                }
                .domScreen()
                .accessibilityIdentifier("folder-home-empty")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        header(home)
                        if !home.toCheck.isEmpty {
                            ReplacementsToCheck(items: home.toCheck)
                        }
                        ForEach(home.groups) { group in
                            VStack(alignment: .leading, spacing: 12) {
                                FactGroupHeading(group: group)
                                LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                                    ForEach(group.tiles) { FactTile(tile: $0) }
                                }
                            }
                        }
                        if !home.comingUp.isEmpty {
                            ComingUpCard(items: home.comingUp)
                        }
                        if !home.lettersToReadAgain.isEmpty {
                            ReadFolderAgainButton(home: home, isAsking: $isAskingReadAgain)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 900, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(DomTheme.paper)
                .accessibilityIdentifier("folder-home")
            }
        }
        .readFolderAgainAlert(home, isPresented: $isAskingReadAgain, model: model)
    }

    private func header(_ home: FolderHome) -> some View {
        let letters = home.letterCount == 1 ? "1 letter" : "\(home.letterCount) letters"
        return VStack(alignment: .leading, spacing: 4) {
            Text(FolderPath(path: path)?.name ?? path)
                .font(.title.weight(.semibold))
                .tracking(tracking)
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("What you have now, from \(letters)")
                .font(.subheadline)
                .foregroundStyle(DomTheme.muted)
            if home.readingAgain > 0 {
                ReadingAgainLine(home: home).padding(.top, 4)
            }
        }
    }

    private var columns: [GridItem] {
        let column = GridItem(.flexible(), spacing: 12, alignment: .top)
        return dynamicTypeSize.isAccessibilitySize ? [column] : [column, column]
    }
}
#endif
