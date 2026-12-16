import DomCore
import SwiftUI

/// What came in: ready to file, needs a look, being read. Tap a letter to check and file it.
/// The gear opens Settings; the initials open the Me page.
struct InboxView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var navigation = model.navigation
        NavigationStack(path: $navigation.inboxPath) {
            InboxContent()
                .navigationTitle("Inbox")
                .toolbar {
                    if Flavor.current.isTest && !Flavor.storeLook {
                        ToolbarItem(placement: .navigation) { TestBadge().fixedSize() }
                            .sharedBackgroundVisibility(.hidden)
                    }
                    #if os(iOS)
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add from Files", systemImage: "folder.badge.plus") { model.isImporting = true }
                    }
                    #endif
                    ToolbarItem(placement: .primaryAction) {
                        Button("Settings", systemImage: "gearshape") { navigation.isShowingSettings = true }
                    }
                    #if os(iOS)
                    ToolbarItem(placement: .primaryAction) {
                        MeButton { navigation.inboxPath.append(.me) }
                    }
                    #endif
                }
                .routeDestinations()
        }
        .sheet(isPresented: $navigation.isShowingSettings) { SettingsView() }
    }
}

/// The Inbox list, in the iPhone's Inbox tab and in the Mac window's middle column.
struct InboxContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch (model.load, model.library) {
        case (.failed, _):
            ContentUnavailableView {
                Label("Can't open your folder", systemImage: "exclamationmark.icloud")
            } description: {
                Text("Check that iCloud Drive is on, then pull down to try again.")
            } actions: {
                Button("Choose Folder Again") { model.chooseAgain() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .domScreen()
            .refreshable { await model.refresh() }
        case (.loaded, let library?):
            let inbox = library.inbox
            if inbox.isEmpty {
                InboxEmptyView()
            } else {
                list(inbox)
            }
        default:
            ProgressView("Opening your folder…")
                .domScreen()
        }
    }

    private func list(_ inbox: [LibraryItem]) -> some View {
        let ready = inbox.filter { $0.status == .ready }
        let needsLook = inbox.filter { $0.status == .needsLook }
        let beingRead = inbox.filter { $0.status == .beingRead }
        let sentence = InboxSentence.text(
            ready: ready.count, needsLook: needsLook.count, beingRead: beingRead.count,
            hour: Calendar.current.component(.hour, from: .now)
        )
        let asking = ready.filter { $0.details?.forYou == .asking }
        return ScrollViewReader { proxy in
            RouteList {
                if RuleIdeaCard.isShown(model.filing) {
                    RuleIdeaCard()
                        .cardRow()
                }
                if let sentence {
                    Text(sentence)
                        .font(.title3)
                        .foregroundStyle(DomTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                if let first = asking.first {
                    Button {
                        withAnimation(reduceMotion ? nil : .smooth) { proxy.scrollTo(Self.questionID(first), anchor: .center) }
                    } label: {
                        Label(Self.askingLine(asking.count), systemImage: "person.crop.circle.badge.questionmark")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(DomTheme.ink)
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the first one.")
                    .accessibilityIdentifier("not-for-you-line")
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 12, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                if let line = model.readerLine {
                    ReaderLineView(line: line, household: model.readingChoice.choice?.reader)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 12, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                if !ready.isEmpty {
                    Section {
                        ForEach(ready) { item in
                            let suggestion = model.placement.suggestion(for: item)
                            RouteCard(.document(item.details!.id)) { InboxRow(item: item, reader: model.reader, suggestion: suggestion) }
                                .accessibilityActions {
                                    if let suggestion, !suggestion.isNew {
                                        Button("File in \(suggestion.path.name)") { Task { await model.filing.file(item, in: suggestion.path) } }
                                    }
                                }
                            if let details = item.details, details.forYou == .asking {
                                AddresseeCard(details: details, onCard: true)
                                    .id(Self.questionID(item))
                                    .cardRow()
                            }
                        }
                        FileAllButton()
                    } header: {
                        SectionHeader(title: "Ready to file", count: ready.count)
                    }
                }
                if !needsLook.isEmpty {
                    Section {
                        ForEach(needsLook) { item in
                            RouteCard(.document(item.details!.id)) { InboxRow(item: item, reader: model.reader) }
                        }
                    } header: {
                        SectionHeader(title: "Needs a look", count: needsLook.count)
                    }
                }
                if !beingRead.isEmpty {
                    Section {
                        ForEach(beingRead) { item in
                            InboxRow(
                                item: item, reader: model.reader, detailsUnreadable: model.detailsUnreadable(item),
                                waitsForICloud: model.waitsForICloud(item.details?.id), firstSort: model.firstSort(for: item),
                                findings: model.findings(for: item)
                            )
                                .cardRow()
                        }
                    } header: {
                        SectionHeader(title: "Being read", count: beingRead.count)
                    }
                }
            }
            // Under Reduce Motion rows change in place: a List can't fade a row out without the rows below sliding up.
            .animation(reduceMotion ? nil : .snappy, value: inbox.map(\.id))
            .animation(reduceMotion ? nil : .snappy, value: RuleIdeaCard.isShown(model.filing))
            .animation(reduceMotion ? nil : .snappy, value: model.readerLine)
            .animation(reduceMotion ? nil : .snappy, value: asking.map(\.id))
            .refreshable { await model.refresh() }
        }
    }

    static func questionID(_ item: LibraryItem) -> String {
        "not-for-you-\(item.id)"
    }

    /// "1 letter asks: Not for you?", "2 letters ask: Not for you?"
    static func askingLine(_ count: Int) -> String {
        count == 1 ? "1 letter asks: Not for you?" : "\(count) letters ask: Not for you?"
    }
}

/// Files every ready letter whose suggested folder exists; a letter for a new folder is filed one by one.
private struct FileAllButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("File all as suggested") {
            Task { await model.filing.fileAllAsSuggested() }
        }
        .buttonStyle(PrimaryButtonStyle(isBusy: model.filing.isFilingAll))
        .disabled(model.filing.fileableAsSuggested.isEmpty || model.filing.isFilingAll)
        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 6, trailing: 0))
        .listRowSeparator(.hidden)
        #if os(iOS)
        .listRowBackground(Color.clear)
        #endif
    }
}
