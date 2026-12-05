@testable import DomCore
import Testing

struct RecentSearchesTests {
    private func words(_ text: String) -> RecentSearch {
        RecentSearch(token: nil, words: text)!
    }

    @Test func newestFirstEachSearchOnceIgnoringCase() {
        var recents = RecentSearches()
        recents.remember(words("car tax"))
        recents.remember(RecentSearch(token: .topic("Insurance"), words: "")!)
        recents.remember(words("Car Tax"))
        #expect(recents.stored == ["text:Car Tax", "topic:Insurance"])
    }

    @Test func keepsTheNewestEight() {
        var recents = RecentSearches()
        for number in 1...10 { recents.remember(words("search \(number)")) }
        #expect(recents.searches.count == 8)
        #expect(recents.searches.first == words("search 10"))
        #expect(recents.searches.last == words("search 3"))
    }

    @Test func removeAndClear() {
        var recents = RecentSearches(stored: ["text:one", "text:two"])
        recents.remove(words("ONE"))
        #expect(recents.stored == ["text:two"])
        recents.clear()
        #expect(recents.searches.isEmpty)
    }

    @Test func theStringFormRoundTrips() {
        let stored = ["text:car tax", "topic:Insurance", "sender:Kestrel", "topic:Insurance|policy two", "me:idPaper"]
        let recents = RecentSearches(stored: stored)
        #expect(recents.stored == stored)
        #expect(recents.searches[3] == RecentSearch(token: .topic("Insurance"), words: "policy two"))
    }

    @Test func anEntryThatDoesNotParseIsSkipped() {
        let recents = RecentSearches(stored: ["", "text:", "topic:", "colour:red", "me:unknown", "nonsense", "text:ok"])
        #expect(recents.stored == ["text:ok"])
    }

    @Test func wordsAreTidiedAndNeverHoldTheSeparator() {
        #expect(RecentSearch(token: nil, words: "  car   tax ")?.words == "car tax")
        #expect(RecentSearch(token: .sender("Kestrel"), words: "a|b")?.stored == "sender:Kestrel|a b")
        #expect(RecentSearch(token: nil, words: "   ") == nil)
    }

    @Test func aTokenThatMatchesNothingIsDropped() {
        let recents = RecentSearches(stored: ["text:ins", "topic:Pension", "sender:Kestrel|two", "topic:Insurance"])
        let kept = recents.pruned { $0.name != "Pension" && $0 != .sender("Kestrel") }
        #expect(kept.stored == ["text:ins", "topic:Insurance"])
    }
}
