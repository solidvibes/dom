import Foundation

/// The parts of a letter's text the cleaner hides. Finders add in priority order: an earlier range wins, a range that
/// overlaps one already taken is dropped, never split. `cleaned()` rebuilds the text in one walk.
struct Ranges {
    let text: String
    private(set) var hidden: [(range: Range<String.Index>, kind: DetailKind)] = []

    init(_ text: String) {
        self.text = text
    }

    /// Adds `range` without its outer white space. `false` when it is empty or overlaps a range already taken.
    @discardableResult
    mutating func add(_ range: Range<String.Index>, _ kind: DetailKind) -> Bool {
        let range = trimmed(range)
        guard !range.isEmpty, isFree(range) else { return false }
        hidden.append((range, kind))
        return true
    }

    @discardableResult
    mutating func add(_ range: NSRange, _ kind: DetailKind) -> Bool {
        guard let range = Range(range, in: text) else { return false }
        return add(range, kind)
    }

    func isFree(_ range: Range<String.Index>) -> Bool {
        !hidden.contains { $0.range.overlaps(range) }
    }

    func isFree(_ range: NSRange) -> Bool {
        Range(range, in: text).map(isFree) ?? false
    }

    /// Same original, compared without white space and case, gets the same placeholder; numbers count per kind in
    /// reading order.
    func cleaned() -> CleanedLetter {
        var output = ""
        var swaps: [Swap] = []
        var placeholders: [String: String] = [:]
        var counts: [DetailKind: Int] = [:]
        var position = text.startIndex
        for (range, kind) in hidden.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
            output += text[position..<range.lowerBound]
            let original = String(text[range])
            let key = kind.rawValue + "|" + Self.normalized(original)
            let placeholder: String
            if let known = placeholders[key] {
                placeholder = known
            } else {
                let number = counts[kind, default: 0] + 1
                counts[kind] = number
                placeholder = "[\(kind.word) \(number)]"
                placeholders[key] = placeholder
                swaps.append(Swap(kind: kind, placeholder: placeholder, original: original))
            }
            output += placeholder
            position = range.upperBound
        }
        output += text[position...]
        return CleanedLetter(text: output, swaps: swaps)
    }

    static func normalized(_ value: String) -> String {
        value.filter { !$0.isWhitespace }.lowercased()
    }

    private func trimmed(_ range: Range<String.Index>) -> Range<String.Index> {
        var lower = range.lowerBound
        var upper = range.upperBound
        while lower < upper, text[lower].isWhitespace { lower = text.index(after: lower) }
        while upper > lower, text[text.index(before: upper)].isWhitespace { upper = text.index(before: upper) }
        return lower..<upper
    }
}
