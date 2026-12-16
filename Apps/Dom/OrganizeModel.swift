import DomCore
import Foundation
import Observation

/// The owner's rules, topics and folders, and the tidy-up cards hidden on this device. Each change returns `nil` when
/// it worked, otherwise what to tell the owner.
@MainActor
@Observable
final class OrganizeModel {
    static let notNowTidyKey = "tidyNotNow"

    unowned let app: AppModel
    /// Number cards this device hid with Not now (`TidySuggestion.notNowKey`); one comes back when its letters or
    /// target change.
    private(set) var notNowTidy: Set<String>

    init(app: AppModel) {
        self.app = app
        notNowTidy = Set(app.defaults.stringArray(forKey: Self.notNowTidyKey) ?? [])
    }

    // MARK: Tidy up

    /// Not now: hides the card on this device. Keys of cards no longer offered are let go.
    func hideTidyForNow(_ suggestion: TidySuggestion) {
        let offered = Set(app.plannedTidy.map(\.notNowKey))
        notNowTidy = notNowTidy.intersection(offered).union([suggestion.notNowKey])
        app.defaults.set(Array(notNowTidy).sorted(), forKey: Self.notNowTidyKey)
    }

    // MARK: Rules

    /// Adds the rule, or changes the one with its id.
    func saveRule(_ rule: SortingRule) async -> String? {
        await changeRules { store in
            if store.read().rule(id: rule.id) == nil {
                try store.add(rule)
            } else {
                try store.update(rule)
            }
        }
    }

    /// Several new rules in one write, as Suggest rules adds them.
    func saveRules(_ rules: [SortingRule]) async -> String? {
        await changeRules { try $0.add(rules) }
    }

    /// Declines the ideas the rule was holding back, so the deleted rule doesn't come straight back as one.
    func removeRule(id: String) async -> String? {
        let items = app.library?.items ?? []
        let held = Set(RuleIdeas.find(items: items, rules: app.rules, declined: []).map(\.id))
        app.rules.rules.removeAll { $0.id == id }
        let freed = RuleIdeas.find(items: items, rules: app.rules, declined: []).filter { !held.contains($0.id) }
        return await changeRules { store in
            try store.remove(id: id)
            for idea in freed { try? RuleIdeaChoices.decline(idea.id, in: store.folder) }
        }
    }

    /// Dom Sorter on this Mac applies the change to Inbox at once.
    private func changeRules(_ change: (RuleStore) throws -> Void) async -> String? {
        guard let folder = app.folder else { return nil }
        let message: String?
        do {
            try change(RuleStore(folder: folder))
            app.sortSoon()
            message = nil
        } catch {
            message = switch error as? RuleStoreError {
            case .waitingForICloud: "iCloud is still bringing your rules from another device. Try again in a minute."
            case .newerSchema: "A newer version of \(Flavor.current.appName) saved your rules. Update it on this device to change them."
            case .broken: "The rules file in your folder can't be read, and \(Flavor.current.appName) won't overwrite it."
            case nil: "Check that iCloud Drive is on, then try again."
            }
        }
        await app.refresh()
        return message
    }

    // MARK: Topics

    /// Adds a topic to a top folder's list (the topics for every employer in Work); its folder is made when a letter
    /// is filed into it.
    func addTopic(_ name: String, to area: String) async -> String? {
        guard let folder = app.folder else { return nil }
        guard let cleaned = FolderPath.cleanName(name) else {
            return FileNamer.clean(name).isEmpty
                ? "Type a name for the topic."
                : "Topic names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one."
        }
        if app.topics(ofArea: area).contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame }) {
            return "There's already a topic called “\(cleaned)”."
        }
        let message: String?
        do {
            try TopicStore(folder: folder).addTopic(cleaned, to: area)
            message = nil
        } catch {
            message = Self.message(for: error as? TopicStoreError)
        }
        await app.refresh()
        return message
    }

    /// Gives a top folder the company topics. The list only: a topic's folder is made when a letter is filed into it.
    /// Returns what to tell the person; the caller shows it, since the app-wide notice would close the Settings sheet.
    func useCompanyTopics(in area: String) async -> Notice? {
        guard let folder = app.folder else { return nil }
        let notice: Notice
        do {
            try TopicStore(folder: folder).addTopics(TopicList.companyTopics, to: area)
            notice = Notice(
                title: "Added \(TopicList.companyTopics.count) topics to \(area)",
                message: "A topic's folder is made when you file a letter into it.",
                isGood: true
            )
        } catch {
            notice = Notice(title: "Couldn't add the topics", message: Self.message(for: error as? TopicStoreError))
        }
        await app.refresh()
        return notice
    }

    /// Renames the topic on the list and, where it is made, its folders (every employer folder for a work topic);
    /// letters, suggestions, rules and Recent follow.
    func renameTopic(_ name: String, in area: String, to newName: String) async -> String? {
        guard let folder = app.folder else { return nil }
        let message: String?
        do {
            let renames = try await Task.detached { try FolderEditor(folder: folder).renameTopic(name, in: area, to: newName) }.value
            app.filing.renameRecent(renames)
            app.sortSoon()
            message = nil
        } catch let error as TopicStoreError {
            message = Self.message(for: error)
        } catch {
            message = switch error as? FolderEditorError {
            case .emptyName: "Type a name for the topic."
            case .nameTooLong: "Topic names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one."
            case .nameTaken: "There's already a topic or folder called “\(FolderPath.cleanName(newName) ?? newName)” there. Choose another name."
            case .notFound: "This topic isn't on the list any more."
            case .renameUndone: "Nothing was moved. Check that iCloud Drive is on, then try again."
            case .renamePartlyUndone:
                #if os(macOS)
                "Some of its folders kept the new name. You can rename them back in Finder."
                #else
                "Some of its folders kept the new name. You can rename them back in Files."
                #endif
            case .inbox, .tooDeep, nil: "Check that iCloud Drive is on, then try again."
            }
        }
        await app.refresh()
        return message
    }

    /// Stops suggesting the topic; its folders and letters stay where they are.
    func removeTopic(_ name: String, from area: String) async -> String? {
        guard let folder = app.folder else { return nil }
        let message: String?
        do {
            try TopicStore(folder: folder).removeTopic(name, from: area)
            message = nil
        } catch {
            message = Self.message(for: error as? TopicStoreError)
        }
        await app.refresh()
        return message
    }

    /// Saves a folder's "What's in here" note, cleaned to one line; empty removes it. `key` comes from `TopicList.noteKey`.
    func saveNote(_ text: String, forKey key: String) async -> String? {
        guard let folder = app.folder else { return nil }
        let message: String?
        do {
            try TopicStore(folder: folder).setNote(text, forKey: key)
            message = nil
        } catch {
            message = switch error as? TopicStoreError {
            case .waitingForICloud: "iCloud is still bringing your folders from another device. Try again in a minute."
            case .newerSchema: "A newer version of \(Flavor.current.appName) saved your folders. Update it on this device to change notes."
            case nil: "Check that iCloud Drive is on, then try again."
            }
        }
        await app.refresh()
        return message
    }

    private static func message(for error: TopicStoreError?) -> String {
        switch error {
        case .waitingForICloud: "iCloud is still bringing your topics from another device. Try again in a minute."
        case .newerSchema: "A newer version of \(Flavor.current.appName) saved your topics. Update it on this device to change them."
        case nil: "Check that iCloud Drive is on, then try again."
        }
    }

    // MARK: Folders

    func addFolder(_ name: String) async -> String? {
        guard let folder = app.folder else { return nil }
        let message: String?
        do {
            try FolderEditor(folder: folder).add(name)
            message = nil
        } catch {
            message = Self.message(for: error, name: name)
        }
        await app.refresh()
        return message
    }

    /// Makes a folder inside `parent` (a path such as `Work`).
    func addSubfolder(_ name: String, in parent: String) async -> String? {
        guard let folder = app.folder, let parent = FolderPath(path: parent) else { return nil }
        let message: String?
        do {
            try FolderEditor(folder: folder).addSubfolder(name, in: parent)
            message = nil
        } catch {
            message = Self.message(for: error, name: name)
        }
        await app.refresh()
        return message
    }

    func renameFolder(_ oldName: String, to newName: String) async -> String? {
        guard let folder = app.folder else { return nil }
        let message: String?
        do {
            let renamed = try FolderEditor(folder: folder).rename(oldName, to: newName)
            if let from = FolderPath([oldName]), let to = FolderPath([renamed]) {
                app.filing.renameRecent([FolderRename(from: from, to: to)])
            }
            #if os(macOS)
            if app.navigation.sidebar == .folder(oldName) { app.navigation.sidebar = .folder(renamed) }
            #endif
            message = nil
        } catch {
            message = Self.message(for: error, name: newName)
        }
        await app.refresh()
        return message
    }

    private static func message(for error: Error, name: String) -> String {
        switch error as? FolderEditorError {
        case .emptyName: "Type a name for the folder."
        case .nameTaken: "There's already a folder called “\(FileNamer.clean(name))”. Choose another name."
        case .inbox: "Inbox is where new letters arrive. Choose another name."
        case .notFound: "This folder isn't there any more. Pull down to refresh."
        case .nameTooLong: "Folder names can be up to \(FolderPath.maxNameLength) characters. Choose a shorter one."
        case .tooDeep: "Folders can go 3 levels deep. Make this one a level higher."
        case .renameUndone, .renamePartlyUndone: "Check that iCloud Drive is on, then try again."
        case nil: "Check that iCloud Drive is on, then try again."
        }
    }
}
