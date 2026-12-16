#if os(macOS)
import AppKit
import DomCore
import SwiftUI

/// Settings › Sorting › Rules on the Mac: Inbox on the left, a line to every top folder and on to every folder inside,
/// each folder a card with its rules as sentences. A click selects a folder: its path from Inbox turns Dom blue and a
/// side panel lists its rules, their flags and Dom's suggestions. Things to check sits on top. The map is `RulesMap`;
/// this view only draws it.
struct RulesMapView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var map: RulesMap?
    @State private var selected: FolderPath?
    @State private var chosenThing: String?
    @State private var editing: RuleDraft?
    @State private var problem: String?
    @State private var fullKeyboardAccess = NSApp.isFullKeyboardAccessEnabled

    private static let gap: CGFloat = 48

    private struct Inputs: Equatable {
        let doors: [SortingRule]
        let ideas: [RuleIdea]
        let folders: [String]
        let unmade: Set<String>
        let itemFolders: [String]
        let results: [String: DoorCheck.Result]
    }

    private var inputs: Inputs {
        Inputs(
            doors: model.rules.rules + model.cardDoors, ideas: model.ruleIdeas, folders: model.library?.folderPaths ?? [],
            unmade: model.placement.unmadeTopics(), itemFolders: model.library?.items.map(\.folder) ?? [], results: model.doorResults
        )
    }

    private var selectedNode: RulesMap.Node? { selected.flatMap { map?.node(for: $0) } }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 16) {
                if let map, !map.things.isEmpty {
                    ThingsToCheck(things: map.things, chosen: chosenThing) { thing in
                        guard let node = map.node(for: thing.door.folder) else { return }
                        select(node.folder)
                        chosenThing = thing.id
                        withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(node.id, anchor: .center) }
                    }
                }
                HStack(alignment: .top, spacing: 0) {
                    ScrollView([.horizontal, .vertical]) {
                        if let map {
                            canvas(map)
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Rules map")
                    if let selectedNode {
                        Divider().overlay(DomTheme.line)
                        MapPanel(
                            node: selectedNode, close: { select(nil) }, edit: open,
                            add: { editing = RuleDraft(folder: selectedNode.folder) }, addIdea: add, decline: decline
                        )
                        .frame(width: 300)
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(.snappy, value: selected)
            }
        }
        .padding(24)
        .task(id: inputs) {
            let inputs = inputs
            let built = await Task.detached {
                RulesMap(
                    doors: inputs.doors, ideas: inputs.ideas, folders: inputs.folders, unmade: inputs.unmade,
                    itemFolders: inputs.itemFolders, results: inputs.results
                )
            }.value
            if !Task.isCancelled { map = built }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            fullKeyboardAccess = NSApp.isFullKeyboardAccessEnabled
        }
        .onKeyPress(.escape) {
            guard selected != nil else { return .ignored }
            select(nil)
            return .handled
        }
        .sheet(item: $editing) { RuleSheet(draft: $0) }
        .alert(
            "Couldn't change your rules",
            isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } }),
            presenting: problem
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(problem)
        }
    }

    private func canvas(_ map: RulesMap) -> some View {
        let highlighted = Set(selected.map { map.path(to: $0).compactMap { map.node(for: $0)?.id } } ?? [])
        return VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top, spacing: Self.gap) {
                VStack(alignment: .leading, spacing: 12) {
                    inbox(isOnPath: !highlighted.isEmpty)
                    if map.isEmpty {
                        Text("No rules yet. Hover a folder and click Add rule, or use Suggest rules on a letter.")
                            .font(.footnote)
                            .foregroundStyle(DomTheme.muted)
                            .frame(width: 160, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                column(map.nodes, highlighted: highlighted)
            }
            .backgroundPreferenceValue(MapAnchors.self) { anchors in
                MapLines(links: map.links, highlighted: highlighted, anchors: anchors)
            }
            .fixedSize()
            Text("Where no rule fits, the AI picks the folder.")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
        }
        .padding(4)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func inbox(isOnPath: Bool) -> some View {
        Label {
            Text("Inbox")
                .font(.callout.weight(.semibold))
                .foregroundStyle(DomTheme.ink)
        } icon: {
            Image(systemName: "tray")
                .foregroundStyle(DomTheme.ink)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(DomTheme.surface, in: .capsule)
        .overlay(Capsule().strokeBorder(isOnPath ? DomTheme.accent : .clear, lineWidth: 1.5))
        .mapAnchor(MapLines.inbox)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Inbox, every letter starts here")
    }

    /// The folders at one level, each with the folders inside it to its right.
    private func column(_ nodes: [RulesMap.Node], highlighted: Set<String>) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 12) {
                ForEach(nodes) { node in
                    HStack(alignment: .top, spacing: Self.gap) {
                        FolderCard(
                            node: node, isSelected: selectedNode?.id == node.id,
                            fullKeyboardAccess: fullKeyboardAccess,
                            select: { select(node.folder) },
                            add: { editing = RuleDraft(folder: node.folder) }
                        )
                        .mapAnchor(node.id)
                        .id(node.id)
                        if !node.children.isEmpty {
                            column(node.children, highlighted: highlighted)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(nodes.first.map { $0.folder.depth == 1 ? "Top folders" : "Inside \(FolderPath.display(of: $0.folder.prefix($0.folder.depth - 1).path))" } ?? "")
        )
    }

    // MARK: Actions

    /// A folder chosen on the map (or none): a flag chosen in Things to check no longer shows as selected.
    private func select(_ folder: FolderPath?) {
        selected = folder
        chosenThing = nil
    }

    /// The owner's rule opens in the rule sheet; a card's rule opens its card.
    private func open(_ door: SortingRule) {
        guard case .card(let card, let slot) = door.source else {
            editing = RuleDraft(door)
            return
        }
        model.navigation.show(.card(card, slot: slot))
    }

    private func add(_ idea: RuleIdea) {
        Task {
            if let message = await model.filing.addIdea(idea, fromCard: false) { problem = message }
        }
    }

    private func decline(_ idea: RuleIdea) {
        Task { await model.filing.declineIdea(idea) }
    }
}

/// The selected folder's rules beside the map: "Letters come in here when:", each rule with its flags, Dom's
/// suggestions with Add and No thanks, and the one button "Add rule".
private struct MapPanel: View {
    let node: RulesMap.Node
    let close: () -> Void
    let edit: (SortingRule) -> Void
    let add: () -> Void
    let addIdea: (RuleIdea) -> Void
    let decline: (RuleIdea) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            List {
                DomSection("Letters come in here when:") {
                    if node.doors.isEmpty {
                        Text("No rules. Letters land here when the AI picks it or you file them.")
                            .foregroundStyle(DomTheme.muted)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                    ForEach(node.doors) { block in
                        DoorRow(door: block.door) { edit(block.door) }
                    }
                }
                if !node.ideas.isEmpty {
                    DomSection("Dom suggests") {
                        ForEach(node.ideas) { idea in
                            ideaRow(idea)
                        }
                    }
                }
            }
            .domList()
            Button("Add rule", action: add)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityHint("Opens a new rule for letters that go into \(node.folder.name).")
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .background(DomTheme.paper)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rules for \(node.folder.display)")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if node.folder.depth > 1 {
                    Text(FolderPath.display(of: node.folder.prefix(node.folder.depth - 1).path))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DomTheme.muted)
                }
                Text(node.folder.name)
                    .font(.title2.bold())
                    .foregroundStyle(DomTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DomTheme.muted)
                    .frame(width: 28, height: 28)
                    .background(DomTheme.surface, in: .circle)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .help("Close")
            .accessibilityLabel("Close the rules for \(node.folder.name)")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private func ideaRow(_ idea: RuleIdea) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(idea.rule.summary)
                    .foregroundStyle(DomTheme.ink)
                Text("Dom suggests · \(idea.count == 1 ? "1 letter" : "\(idea.count) letters") here")
                    .font(.subheadline)
                    .foregroundStyle(DomTheme.muted)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 6) {
                Button("Add") { addIdea(idea) }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityLabel("Add \(idea.rule.summary)")
                Button("No thanks") { decline(idea) }
                    .buttonStyle(SecondaryButtonStyle(onCard: true, isMain: true))
                    .accessibilityLabel("No thanks to \(idea.rule.summary)")
            }
        }
        .padding(.vertical, 4)
    }
}
#endif
