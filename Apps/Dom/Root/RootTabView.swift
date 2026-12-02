import DomCore
import SwiftUI
import UniformTypeIdentifiers

#if os(iOS)
/// Inbox · Upcoming · Folders · Search: a floating glass bar sized like iOS 26's own, with the round + button beside it.
/// + opens a small sheet with Scan and Browse; Scan zooms from + into the scanner and back. The bar steps aside while a screen is pushed, so its actions stay clear.
/// On a wide screen (the iPhone Duo open) iOS's own tab bar takes over: a column on the right edge, under the screen's actions,
/// as Mail does on the Duo. + is its last item, so it stays at the bottom on every screen.
struct RootTabView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var scanZoom
    /// The sample bar and the tab bar float over the tabs; a tab's screens don't take a TabView's inset, so each keeps clear itself.
    @State private var barsHeight: CGFloat = 0
    /// The home indicator's inset. The tab bar is placed from it, because iOS 26 doesn't let it ignore the safe area here.
    @State private var bottomInset: CGFloat = 0
    @State private var showsAdd = false
    /// What the add sheet's choice starts once the sheet is gone, so the scanner or Files doesn't open over it.
    @State private var addChoice: AddChoice?

    var body: some View {
        @Bindable var model = model
        @Bindable var navigation = model.navigation
        TabView(selection: selection) {
            Tab(DomTab.inbox.title, systemImage: DomTab.inbox.systemImage, value: RootTab.tab(.inbox)) {
                InboxView().hidingSystemTabBar(!usesSystemTabBar)
            }
            Tab(DomTab.upcoming.title, systemImage: DomTab.upcoming.systemImage, value: RootTab.tab(.upcoming)) {
                UpcomingView().hidingSystemTabBar(!usesSystemTabBar)
            }
            Tab(DomTab.folders.title, systemImage: DomTab.folders.systemImage, value: RootTab.tab(.folders)) {
                FoldersView().hidingSystemTabBar(!usesSystemTabBar)
            }
            Tab(DomTab.search.title, systemImage: DomTab.search.systemImage, value: RootTab.tab(.search)) {
                SearchView().hidingSystemTabBar(!usesSystemTabBar)
            }
            if usesSystemTabBar {
                Tab("Add", systemImage: "plus", value: RootTab.add) { DomTheme.paper }
            }
        }
        .environment(\.floatingBarsHeight, barsHeight)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let offer = model.filing.ruleOffer {
                    RuleOfferToast(offer: offer)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
                if let offer = model.filing.undoOffer {
                    UndoToast(offer: offer)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
                VStack(spacing: 8) {
                    if model.isSample {
                        SampleBar()
                            .clipShape(.capsule)
                            .padding(.horizontal, 21)
                    }
                    if !isPushed && !usesSystemTabBar {
                        DomTabBar(selection: $navigation.tab, scanZoom: scanZoom, add: { showsAdd = true }, choose: start)
                        .frame(maxWidth: DomTheme.readableWidth)
                        .padding(.bottom, DomTabBar.bottomGap - bottomInset)
                            .transition(reduceMotion ? .opacity : .offset(y: 120).combined(with: .opacity))
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barsHeight = $0 }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35), value: model.filing.undoOffer?.id)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.35), value: model.filing.ruleOffer?.id)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.3), value: model.filing.ruleOffer?.saved)
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.3), value: isPushed)
        }
        .sensoryFeedback(.selection, trigger: model.navigation.tab)
        .onChange(of: model.navigation.tab) { _, tab in
            if tab == .search && model.navigation.searchPath.isEmpty { model.navigation.isSearchPresented = true }
        }
        .sheet(isPresented: $showsAdd, onDismiss: {
            if let choice = addChoice {
                addChoice = nil
                start(choice)
            }
        }) {
            AddSheet { choice in
                addChoice = choice
                showsAdd = false
            }
        }
        .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { result in
            guard case .success(let files) = result, !files.isEmpty else { return }
            model.navigation.tab = .inbox
            Task { await model.addToInbox(files) }
        }
        .fullScreenCover(isPresented: Binding(get: { model.scan.step != nil }, set: { if !$0 { model.scan.end() } })) {
            ScanFlowView(session: model.scan)
                .zoomTransition(from: DomTabBar.scanID, in: scanZoom)
        }
    }

    private var usesSystemTabBar: Bool { sizeClass == .regular }

    /// Picking + in iOS's tab bar opens the add sheet and leaves the tab as it was.
    private var selection: Binding<RootTab> {
        Binding {
            .tab(model.navigation.tab)
        } set: { picked in
            switch picked {
            case .tab(let tab): model.navigation.tab = tab
            case .add: showsAdd = true
            }
        }
    }

    private func start(_ choice: AddChoice) {
        switch choice {
        case .scan: Task { await model.startScan() }
        case .browse: model.isImporting = true
        }
    }

    private var isPushed: Bool {
        switch model.navigation.tab {
        case .inbox: !model.navigation.inboxPath.isEmpty
        case .upcoming: !model.navigation.upcomingPath.isEmpty
        case .folders: !model.navigation.foldersPath.isEmpty
        case .search: !model.navigation.searchPath.isEmpty
        }
    }
}

private enum RootTab: Hashable {
    case tab(DomTab)
    case add
}

private extension View {
    func hidingSystemTabBar(_ hidden: Bool) -> some View {
        toolbarVisibility(hidden ? .hidden : .automatic, for: .tabBar)
    }
}

/// The glass bar and the round + button, drawn by Dom because iOS's own bar fills the width.
/// Height, bottom gap, side margins, pill, icon and label sizes are measured from iOS 26's tab bar on an iPhone 17.
struct DomTabBar: View {
    static let scanID = "scan"
    /// From the bottom edge of the screen to the bottom of the bar.
    static let bottomGap: CGFloat = 21
    private static let height: CGFloat = 62

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pill
    @Binding var selection: DomTab
    let scanZoom: Namespace.ID
    let add: () -> Void
    let choose: (AddChoice) -> Void

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    ForEach(DomTab.allCases) { tab in
                        tabButton(tab)
                    }
                }
                .padding(4)
                .frame(height: Self.height)
                .domGlass(.regular.interactive(), in: .capsule)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Tabs")

                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(DomTheme.onPrimary)
                        .frame(width: Self.height, height: Self.height)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .domGlass(.regular.tint(DomTheme.ink).interactive(), solid: DomTheme.ink, in: .circle)
                .matchedTransitionSource(id: Self.scanID, in: scanZoom)
                .accessibilityLabel("Add")
                .accessibilityHint("Scan a paper letter or browse Files for PDFs and photos.")
                .accessibilityAction(named: "Scan") { choose(.scan) }
                .accessibilityAction(named: "Browse Files") { choose(.browse) }
            }
        }
        .padding(.horizontal, 21)
    }

    private func tabButton(_ tab: DomTab) -> some View {
        let selected = selection == tab
        return Button {
            if reduceMotion {
                selection = tab
            } else {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { selection = tab }
            }
        } label: {
            VStack(spacing: 1) {
                Image(systemName: tab.systemImage)
                    .symbolVariant(selected ? .fill : .none)
                    .font(.system(size: 23, weight: .medium))
                    .frame(height: 28)
                Text(tab.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? DomTheme.ink : DomTheme.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if selected {
                    Capsule()
                        .fill(DomTheme.tabPill)
                        .matchedGeometryEffect(id: "pill", in: pill)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer()
    }
}
#endif

struct UndoToast: View {
    @Environment(AppModel.self) private var model
    let offer: UndoOffer

    var body: some View {
        HStack(spacing: 12) {
            Label {
                Text(offer.message).foregroundStyle(DomTheme.ink)
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(DomTheme.success)
            }
            .font(.subheadline.weight(.medium))
            Spacer(minLength: 8)
            Button("Undo") {
                Task { await model.filing.undoFiling() }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(DomTheme.ink)
            .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .domGlass(.regular, in: .capsule)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }
}
