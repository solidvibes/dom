import DomCore
import SwiftUI

/// The words of a folder home.
enum FolderHomeWords {
    static let emptyTitle = "Nothing on cards yet"

    static func emptyMessage(_ home: CardsHome) -> String {
        guard let kind = home.kind else { return "Letters in this folder don't fill cards." }
        return "\(Flavor.current.appName) fills a card for each \(kind.noun) from the letters you file here."
    }

    static func plural(_ kind: CardKind?, _ count: Int) -> String {
        let noun = kind?.noun ?? "card"
        if count == 1 { return "1 \(noun)" }
        return "\(count) \(kind == .person ? "people" : kind == .company ? "companies" : noun + "s")"
    }

    /// "2 cars · 1 current"
    static func count(_ home: CardsHome) -> String? {
        let all = home.cards.count + home.earlier.count
        guard all > 0 else { return nil }
        let total = plural(home.kind, all)
        return home.earlier.isEmpty ? total : "\(total) · \(home.cards.count) current"
    }

    /// "Car now keeps one card per car. Read folder again to fill the cards from your 14 older letters."
    static func banner(_ home: CardsHome) -> String {
        let name = FolderPath(path: home.path)?.top ?? home.path
        let letters = home.oldLetters == 1 ? "1 older letter" : "your \(home.oldLetters) older letters"
        return "\(name) now keeps one card per \(home.kind?.noun ?? "thing"). Read folder again to fill the cards from \(letters)."
    }
}

/// "Coming up": each current card's next deadlines, soonest first; a row opens the card at its section.
struct ComingUpCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let items: [CardsHome.ComingUp]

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

    private func row(_ item: CardsHome.ComingUp) -> some View {
        let date = DomFormat.day(item.deadline.day, withYear: true)
        return Button {
            model.navigation.show(.card(item.card, slot: item.slot))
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
        .accessibilityHint("Opens the card.")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("coming-up-row")
    }

    @ViewBuilder
    private func words(_ item: CardsHome.ComingUp, _ date: String) -> some View {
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

/// "Earlier": past cards, folded until opened.
struct EarlierCards: View {
    @State private var isOpen = false
    let things: [CardsHome.Thing]

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            VStack(spacing: 12) {
                ForEach(things) { CardSummary(thing: $0) }
            }
            .padding(.top, 12)
        } label: {
            SectionHeader(title: "Earlier", count: things.count)
        }
        .tint(DomTheme.ink)
        .accessibilityIdentifier("earlier")
    }
}

/// "Car now keeps one card per car. Read folder again to fill the cards from your 14 older letters." with the button.
struct ReadAgainBanner: View {
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let home: CardsHome
    @Binding var isAsking: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(FolderHomeWords.banner(home))
                .font(.subheadline)
                .foregroundStyle(DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Button("Read folder again") { isAsking = true }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("banner-read-folder-again")
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DomTheme.surface, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("read-again-banner")
    }
}

/// Read folder again; off while the folder is still being read again.
struct ReadFolderAgainButton: View {
    let home: CardsHome
    @Binding var isAsking: Bool

    var body: some View {
        Button("Read folder again", systemImage: "arrow.clockwise") {
            isAsking = true
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(home.readingAgain > 0)
        .accessibilityHint("\(Flavor.current.appName) reads every letter here again and fills the cards.")
        .accessibilityIdentifier("read-folder-again")
    }
}

/// "Reading Car again: 9 letters left." with a small spinner, or that Dom Sorter hasn't been seen.
struct ReadingAgainLine: View {
    @Environment(AppModel.self) private var model
    let home: CardsHome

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
    func readFolderAgainAlert(_ home: CardsHome, isPresented: Binding<Bool>, model: AppModel) -> some View {
        let count = home.lettersToReadAgain.count
        let name = FolderPath(path: home.path)?.name ?? home.path
        return alert(count == 1 ? "Read 1 letter again?" : "Read \(count) letters again?", isPresented: isPresented) {
            Button(count == 1 ? "Read 1 Letter Again" : "Read \(count) Letters Again") {
                Task { await model.details.readFolderAgain(home.path) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(Flavor.current.appName) on your Mac reads each letter in \(name) again and fills its cards, oldest first. Names, folders and to-dos stay as they are.")
        }
    }
}

#if os(iOS)
/// The folder home as rows of the folder screen's list, under an old folder's tidy-up card and above the subfolders.
/// Without cards it is a compact card, but only when the folder has letters.
struct FolderHomeRows: View {
    @Environment(AppModel.self) private var model
    @ScaledMetric(relativeTo: .body) private var padding: CGFloat = 20
    let home: CardsHome
    let hasLetters: Bool
    @Binding var isAskingReadAgain: Bool

    var body: some View {
        Group {
            if let target = model.noteTarget(home.path) {
                FolderNoteRow(target: target).cardRow()
            }
            if let count = FolderHomeWords.count(home) {
                Text(count)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
                    .plainRow()
            }
            if home.readingAgain > 0 {
                ReadingAgainLine(home: home)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .plainRow()
            }
            if home.asksToReadAgain {
                ReadAgainBanner(home: home, isAsking: $isAskingReadAgain).cardRow()
            }
            if !home.questions.isEmpty {
                CardQuestionsCard(questions: home.questions, choices: home.choices).cardRow()
            }
            ForEach(home.cards) { CardSummary(thing: $0).cardRow() }
            if !home.comingUp.isEmpty {
                ComingUpCard(items: home.comingUp).cardRow()
            }
            if !home.earlier.isEmpty {
                EarlierCards(things: home.earlier).cardRow()
            }
            if home.isEmpty, hasLetters, home.kind != nil, !home.asksToReadAgain {
                VStack(alignment: .leading, spacing: 4) {
                    Text(FolderHomeWords.emptyTitle).font(.headline).foregroundStyle(DomTheme.ink)
                    Text(FolderHomeWords.emptyMessage(home))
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
            if home.kind != nil, !home.lettersToReadAgain.isEmpty, !home.asksToReadAgain {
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
/// The folder home on the Mac's right side while no letter or card is picked: the folder's cards, two columns, one
/// at accessibility text sizes.
struct FolderHomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var tracking: CGFloat = -0.4
    let path: String

    @State private var isAskingReadAgain = false

    var body: some View {
        let home = model.cardsHome(path)
        Group {
            if home.isEmpty, !home.asksToReadAgain {
                ContentUnavailableView {
                    Label(FolderHomeWords.emptyTitle, systemImage: "rectangle.stack")
                } description: {
                    Text(FolderHomeWords.emptyMessage(home))
                } actions: {
                    if let target = model.noteTarget(path) {
                        FolderNoteRow(target: target).frame(maxWidth: 480)
                    }
                    if home.readingAgain > 0 {
                        ReadingAgainLine(home: home)
                    }
                    if home.kind != nil, !home.lettersToReadAgain.isEmpty {
                        ReadFolderAgainButton(home: home, isAsking: $isAskingReadAgain)
                    }
                }
                .domScreen()
                .accessibilityIdentifier("folder-home-empty")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 32) {
                        header(home)
                        if let target = model.noteTarget(path) {
                            FolderNoteRow(target: target)
                        }
                        if home.asksToReadAgain {
                            ReadAgainBanner(home: home, isAsking: $isAskingReadAgain)
                        }
                        if !home.questions.isEmpty {
                            CardQuestionsCard(questions: home.questions, choices: home.choices)
                        }
                        if !home.cards.isEmpty {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                                ForEach(home.cards) { CardSummary(thing: $0) }
                            }
                        }
                        if !home.comingUp.isEmpty {
                            ComingUpCard(items: home.comingUp)
                        }
                        if !home.earlier.isEmpty {
                            EarlierCards(things: home.earlier)
                        }
                        if home.kind != nil, !home.lettersToReadAgain.isEmpty, !home.asksToReadAgain {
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

    private func header(_ home: CardsHome) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(FolderPath(path: path)?.name ?? path)
                .font(.title.weight(.semibold))
                .tracking(tracking)
                .foregroundStyle(DomTheme.ink)
                .accessibilityAddTraits(.isHeader)
            if let count = FolderHomeWords.count(home) {
                Text(count)
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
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
