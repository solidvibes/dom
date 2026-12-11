#if os(macOS)
import DomCore
import SwiftUI

/// Settings › Sorting › Scheme on the Mac: how a letter finds its folder, drawn left to right. Letter → the rules on
/// the top folders → the top folders → the rules inside → subfolders → and one level more. Folders with no rule at or
/// below them fold into "6 more folders". ＋ after a folder (or after Letter) adds a rule that leads one level down;
/// a click on a rule edits it. Things to check sits on top. The layout is `DoorScheme`; this view only draws it.
struct SchemeView: View {
    @Environment(AppModel.self) private var model
    @State private var scheme: DoorScheme?
    /// The levels whose folded folders are shown, by parent ("" for the top).
    @State private var unfolded: Set<String> = []
    @State private var selected: String?
    @State private var chosenThing: String?
    @State private var editing: Edit?
    @State private var problem: String?

    /// The rule sheet, with Go to limited when it was opened from ＋.
    struct Edit: Identifiable {
        let draft: RuleDraft
        let limit: FolderPicker.Limit?
        var id: String { draft.id }
    }

    private struct Inputs: Equatable {
        let doors: [SortingRule]
        let ideas: [RuleIdea]
        let folders: [String]
        let unmade: Set<String>
        let results: [String: DoorCheck.Result]
    }

    private var inputs: Inputs {
        Inputs(
            doors: model.rules.rules + model.cardDoors, ideas: model.ruleIdeas, folders: model.library?.folderPaths ?? [],
            unmade: model.placement.unmadeTopics(), results: model.doorResults
        )
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 16) {
                if let scheme, !scheme.things.isEmpty {
                    ThingsToCheck(things: scheme.things, chosen: chosenThing) { thing in
                        chosenThing = thing.id
                        selected = thing.door.id
                        withAnimation(.snappy) { proxy.scrollTo(thing.door.id, anchor: .center) }
                    }
                }
                ScrollView([.horizontal, .vertical]) {
                    if let scheme {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(alignment: .top, spacing: 0) {
                                letter(canAdd: !(scheme.root.branches.isEmpty && scheme.root.folded.isEmpty))
                                level(scheme.root)
                            }
                            .fixedSize()
                            if scheme.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("No rules yet")
                                        .font(.headline)
                                        .foregroundStyle(DomTheme.ink)
                                    Text("Click ＋ to add one, or use Make this a rule… on a letter.")
                                        .foregroundStyle(DomTheme.muted)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(4)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Sorting scheme")
            }
        }
        .padding(24)
        .task(id: inputs) {
            let inputs = inputs
            scheme = await Task.detached {
                DoorScheme(doors: inputs.doors, ideas: inputs.ideas, folders: inputs.folders, unmade: inputs.unmade, results: inputs.results)
            }.value
        }
        .sheet(item: $editing) { RuleSheet(draft: $0.draft, limit: $0.limit) }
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

    // MARK: Letter

    private func letter(canAdd: Bool) -> some View {
        VStack(spacing: 8) {
            VStack(spacing: 2) {
                Text("Letter")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(DomTheme.ink)
                Text("every letter")
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
            .frame(width: 64)
            .schemeBox(.folder)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Every letter starts here")
            if canAdd {
                plus(help: "Add a rule that leads to a top folder", accessibility: "Add a rule for a top folder") {
                    editing = Edit(draft: RuleDraft(), limit: .top)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: Levels

    /// The folders at one level, each with its rules and the level inside, then "No rule fits: the AI picks" and the
    /// folded folders.
    private func level(_ level: DoorScheme.Level) -> AnyView {
        let key = level.parent?.path.lowercased() ?? ""
        let isOpen = unfolded.contains(key)
        return AnyView(
            VStack(alignment: .leading, spacing: 12) {
                ForEach(level.branches) { branch in
                    self.branch(branch, in: level)
                }
                HStack(alignment: .top, spacing: 0) {
                    HStack(spacing: 0) {
                        SchemeArrow(dashed: true)
                        Text(level.parent == nil ? "No rule fits: the AI picks" : "No rule fits: the AI picks inside")
                            .font(.footnote)
                            .foregroundStyle(DomTheme.muted)
                            .frame(width: SchemeBlock.width - 24)
                            .schemeBox(.dashed)
                            .accessibilityLabel(level.parent.map { "When no rule fits, the AI picks a folder inside \($0.name)" }
                                ?? "When no rule fits, the AI picks the folder")
                        if !level.folded.isEmpty {
                            SchemeArrow(dashed: true)
                        }
                    }
                    .fixedSize()
                    if isOpen {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(level.folded) { folder($0) }
                            fold(key, count: level.folded.count, isOpen: true)
                        }
                    } else if !level.folded.isEmpty {
                        fold(key, count: level.folded.count, isOpen: false)
                    }
                }
                .fixedSize()
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(level.parent.map { "Level \(level.depth), inside \($0.name)" } ?? "Level 1, the top folders")
        )
    }

    /// A folder at a level: the rules that lead into it (or a plain line when it has none and lets letters through),
    /// the folder, and the level inside it.
    private func branch(_ branch: DoorScheme.Branch, in level: DoorScheme.Level) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if branch.doors.isEmpty {
                    passThrough
                }
                ForEach(branch.doors) { block in
                    HStack(spacing: 0) {
                        SchemeArrow()
                        SchemeBlock(
                            block: block, level: level, folder: branch.folder, isSelected: selected == block.id,
                            open: { open(block) }, add: { add(block) }, decline: { decline(block) }
                        )
                        SchemeArrow()
                    }
                    .fixedSize()
                    .id(block.id)
                }
            }
            folder(branch)
            if let inside = branch.inside {
                self.level(inside)
            }
        }
        .fixedSize()
    }

    /// A folder with no rule of its own: letters pass through it to the rules inside.
    private var passThrough: some View {
        ZStack(alignment: .top) {
            SchemeArrow(width: SchemeBlock.width + 48)
            Text("no rule")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
                .padding(.top, 2)
        }
        .frame(height: 44)
        .accessibilityHidden(true)
    }

    private func folder(_ branch: DoorScheme.Branch) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(branch.folder.name)
                .font(.callout.weight(.semibold))
                .foregroundStyle(branch.isGone ? DomTheme.muted : DomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if branch.isGone {
                Text("gone")
                    .font(.footnote)
                    .foregroundStyle(DomTheme.muted)
            }
            Spacer(minLength: 0)
            if branch.canAdd {
                HStack {
                    Spacer()
                    plus(
                        help: "Add a rule that leads to a folder in \(branch.folder.name)",
                        accessibility: "Add a rule for a folder in \(branch.folder.name)"
                    ) {
                        editing = Edit(draft: RuleDraft(), limit: .inside(branch.folder))
                    }
                }
            }
        }
        .frame(width: 126, alignment: .leading)
        .frame(minHeight: 28, maxHeight: .infinity, alignment: .top)
        .schemeBox(branch.isGone ? .dashed : .folder)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(folderLabel(branch))
    }

    private func folderLabel(_ branch: DoorScheme.Branch) -> String {
        let rules = branch.doors.isEmpty ? "no rule of its own, letters pass to the rules inside" : branch.doors.count == 1 ? "1 rule" : "\(branch.doors.count) rules"
        return "Folder \(branch.folder.name)\(branch.isGone ? ", gone" : ""), \(branch.inside == nil && branch.doors.isEmpty ? "no rules" : rules)"
    }

    private func fold(_ key: String, count: Int, isOpen: Bool) -> some View {
        Button {
            withAnimation(.snappy) {
                if isOpen { unfolded.remove(key) } else { unfolded.insert(key) }
            }
        } label: {
            Text(isOpen ? "Fold \(count == 1 ? "it" : "them")" : count == 1 ? "1 more folder" : "\(count) more folders")
                .font(.footnote)
                .foregroundStyle(DomTheme.muted)
                .frame(width: 126, alignment: .leading)
                .schemeBox(.dashed)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOpen ? "Fold the folders without rules" : count == 1 ? "1 more folder without rules" : "\(count) more folders without rules")
        .accessibilityHint(isOpen ? "" : "Shows them.")
    }

    private func plus(help: String, accessibility: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.callout.weight(.semibold))
                .foregroundStyle(DomTheme.ink)
                .frame(width: 24, height: 24)
                .background(DomTheme.paper, in: .circle)
                .overlay(Circle().strokeBorder(DomTheme.line, lineWidth: 1.2))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(accessibility)
    }

    // MARK: Actions

    /// A click opens the rule, or a card rule's card.
    private func open(_ block: DoorScheme.Block) {
        selected = block.id
        chosenThing = nil
        guard case .card(let card, let slot) = block.door.source else {
            editing = Edit(draft: RuleDraft(block.door), limit: nil)
            return
        }
        model.navigation.show(.card(card, slot: slot))
    }

    private func idea(_ block: DoorScheme.Block) -> RuleIdea? {
        model.ruleIdeas.first { "idea:\($0.id)" == block.id }
    }

    private func add(_ block: DoorScheme.Block) {
        guard let idea = idea(block) else { return }
        Task {
            if let message = await model.filing.addIdea(idea, fromCard: false) { problem = message }
        }
    }

    private func decline(_ block: DoorScheme.Block) {
        guard let idea = idea(block) else { return }
        Task { await model.filing.declineIdea(idea) }
    }
}
#endif
