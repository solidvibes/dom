import DomCore
import Foundation
import Observation

/// Recent searches, kept on this device in the app's defaults (never in the Dom folder), and what to suggest while typing.
@MainActor
@Observable
final class SearchModel {
    static let recentsKey = "recentSearches"

    unowned let app: AppModel
    private var recents: RecentSearches

    init(app: AppModel) {
        self.app = app
        recents = RecentSearches(stored: app.defaults.stringArray(forKey: Self.recentsKey) ?? [])
    }

    /// The remembered searches whose token still matches a letter.
    var recentSearches: [RecentSearch] {
        pruned(recents).searches
    }

    func suggestions(for query: String) -> [SearchSuggestion] {
        guard let library = app.library else { return [] }
        return SearchSuggestions.suggest(query: query, library: library, topics: app.topics, profile: app.profile)
    }

    func remember(token: SearchToken?, words: String) {
        guard let search = RecentSearch(token: token, words: words) else { return }
        recents = pruned(recents)
        recents.remember(search)
        save()
    }

    func remove(_ search: RecentSearch) {
        recents.remove(search)
        save()
    }

    func clearRecents() {
        recents.clear()
        save()
    }

    private func pruned(_ recents: RecentSearches) -> RecentSearches {
        guard let library = app.library else { return recents }
        let profile = app.profile
        return recents.pruned { SearchSuggestions.hasLetters($0, library: library, topics: app.topics, profile: profile) }
    }

    private func save() {
        app.defaults.set(recents.stored, forKey: Self.recentsKey)
    }
}
