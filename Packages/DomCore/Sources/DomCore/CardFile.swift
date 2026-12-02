import Foundation

/// A card's visible `.md`, kept as its lines so every line Dom doesn't change stays byte for byte:
///
///     ---
///     dom-card: 5f2c9e1a7b3d4e60
///     dom-kind: car
///     ---
///     # VW Golf · M-AB 1234
///     Status: current
///
///     ## Insurance
///     Insurer: Allianz
///
/// Without `dom-card` in its front matter an `.md` is the owner's own file.
public struct CardFile: Equatable, Sendable {
    /// One `Label: value` line under a `## ` heading.
    public struct Field: Equatable, Sendable {
        /// As written, before the colon.
        public let label: String
        /// Trimmed; empty is an empty slot.
        public let value: String
        public let line: Int
    }

    /// One `## ` heading and the lines up to the next.
    public struct Section: Equatable, Sendable {
        /// As written after `## `.
        public let heading: String
        public let line: Int
        /// The index after the section's last line.
        public let end: Int
        public let fields: [Field]

        /// `Bank account` of `Bank account · Deutsche Bank`.
        public var base: String { heading.components(separatedBy: CardFile.instanceSeparator)[0].trimmingCharacters(in: .whitespaces) }

        /// `Deutsche Bank` of `Bank account · Deutsche Bank`.
        public var instance: String? {
            guard let range = heading.range(of: CardFile.instanceSeparator) else { return nil }
            let rest = heading[range.upperBound...].trimmingCharacters(in: .whitespaces)
            return rest.isEmpty ? nil : rest
        }
    }

    public static let instanceSeparator = " · "
    static let maxLabel = 40
    static let maxFileName = 80

    /// Each line with its own line break, so joining them gives the file back unchanged.
    public private(set) var lines: [String]

    public init(text: String) {
        var lines: [String] = []
        var current = ""
        for character in text {
            current.append(character)
            if character == "\n" || character == "\r\n" || character == "\r" {
                lines.append(current)
                current = ""
            }
        }
        if !current.isEmpty { lines.append(current) }
        self.lines = lines
    }

    public var text: String { lines.joined() }

    // MARK: Reading

    /// The front matter's `key: value` lines, `nil` without front matter.
    public var frontMatter: [String: String]? {
        guard let end = frontMatterEnd else { return nil }
        var values: [String: String] = [:]
        for line in lines[1..<end] {
            let content = Self.content(line)
            guard let colon = content.firstIndex(of: ":") else { continue }
            let key = content[..<colon].trimmingCharacters(in: .whitespaces)
            if values[key] == nil { values[key] = content[content.index(after: colon)...].trimmingCharacters(in: .whitespaces) }
        }
        return values
    }

    public var id: CardID? { frontMatter?["dom-card"].flatMap(CardID.init(hex:)) }

    /// As written; a kind Dom doesn't know reads as `nil`.
    public var kind: CardKind? { frontMatter?["dom-kind"].flatMap { CardKind(rawValue: $0.lowercased()) } }

    /// The `# ` heading.
    public var title: String? {
        titleLine.map { String(Self.content(lines[$0]).dropFirst(2)).trimmingCharacters(in: .whitespaces) }
    }

    /// `Status:` before the first section; missing reads as current.
    public var status: CardStatus {
        guard let line = statusLine else { return .current }
        return CardStatus(text: Self.value(of: Self.content(lines[line])) ?? "")
    }

    public var sections: [Section] {
        let starts = (bodyStart..<lines.count).filter { Self.isSection(lines[$0]) }
        return starts.enumerated().map { index, start in
            let end = index + 1 < starts.count ? starts[index + 1] : lines.count
            var fields: [Field] = []
            for line in (start + 1)..<end {
                guard let (label, value) = Self.field(Self.content(lines[line])) else { continue }
                fields.append(Field(label: label, value: value, line: line))
            }
            let heading = String(Self.content(lines[start]).dropFirst(3)).trimmingCharacters(in: .whitespaces)
            return Section(heading: heading, line: start, end: end, fields: fields)
        }
    }

    // MARK: Editing: only the touched line changes

    /// Rewrites one field line as `Label: value` (or `Label:` when empty), keeping its label and line break.
    public mutating func setValue(_ value: String, atLine line: Int) {
        let content = Self.content(lines[line])
        guard let (label, _) = Self.field(content) else { return }
        lines[line] = Self.fieldLine(label, value) + Self.lineBreak(lines[line])
    }

    /// A new field line after the section's last field (or its heading).
    public mutating func addField(_ label: String, value: String, toSectionAt line: Int) {
        guard let section = sections.first(where: { $0.line == line }) else { return }
        let after = section.fields.last?.line ?? section.line
        endLastLine(at: after)
        lines.insert(Self.fieldLine(label, value) + "\n", at: after + 1)
    }

    /// A new section at the end of the file, with an empty line for each label.
    public mutating func addSection(_ heading: String, labels: [String]) {
        if let last = lines.indices.last {
            endLastLine(at: last)
            if !Self.content(lines[last]).trimmingCharacters(in: .whitespaces).isEmpty { lines.append("\n") }
        }
        lines.append("## \(heading)\n")
        lines += labels.map { Self.fieldLine($0, "") + "\n" }
    }

    /// Takes the section's lines (heading to the next heading) off the file and returns them as they were.
    public mutating func removeSection(at line: Int) -> [String] {
        guard let section = sections.first(where: { $0.line == line }) else { return [] }
        let removed = Array(lines[section.line..<section.end])
        lines.removeSubrange(section.line..<section.end)
        return removed
    }

    /// Lines as they were (a removed section), at the end of the file after an empty line.
    public mutating func appendLines(_ added: [String]) {
        guard !added.isEmpty else { return }
        if let last = lines.indices.last {
            endLastLine(at: last)
            if !Self.content(lines[last]).trimmingCharacters(in: .whitespaces).isEmpty { lines.append("\n") }
        }
        lines += added
        if let last = lines.indices.last { endLastLine(at: last) }
    }

    /// A line as it is, after the section's last line that isn't empty; used to merge iCloud versions.
    mutating func addLine(_ content: String, toSectionAt line: Int) {
        guard let section = sections.first(where: { $0.line == line }) else { return }
        let after = (section.line..<section.end).last { !Self.content(lines[$0]).trimmingCharacters(in: .whitespaces).isEmpty } ?? section.line
        endLastLine(at: after)
        lines.insert(content + "\n", at: after + 1)
    }

    public mutating func setTitle(_ title: String) {
        if let line = titleLine {
            lines[line] = "# \(title)" + Self.lineBreak(lines[line])
        } else {
            lines.insert("# \(title)\n", at: bodyStart)
        }
    }

    public mutating func setStatus(_ status: CardStatus) {
        if let line = statusLine {
            lines[line] = "Status: \(status.text)" + Self.lineBreak(lines[line])
        } else {
            let after = titleLine ?? (bodyStart - 1)
            if after >= 0 { endLastLine(at: after) }
            lines.insert("Status: \(status.text)\n", at: after + 1)
        }
    }

    /// A new card's file: front matter, title, current status and each section with empty lines.
    public static func make(id: CardID, kind: CardKind, title: String, sections: [CardSection]) -> CardFile {
        var file = CardFile(text: "---\ndom-card: \(id.hex)\ndom-kind: \(kind.rawValue)\n---\n# \(title)\nStatus: current\n")
        for section in sections {
            file.addSection(section.name, labels: section.fields.map(\.label))
        }
        return file
    }

    /// A title as a file name: no `/`, `:` or `\`, no control or direction characters, no leading dot,
    /// at most 80 characters; `Card` when nothing is left.
    public static func fileName(for title: String) -> String {
        let kept = title.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) && !FileNamer.bidiControls.contains($0) }
        let text = String(String.UnicodeScalarView(kept)).filter { !["/", ":", "\\"].contains($0) }
        let collapsed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let name = String(collapsed.drop { $0 == "." || $0 == " " }.prefix(maxFileName)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Card" : name
    }

    // MARK: Lines

    private var frontMatterEnd: Int? {
        guard let first = lines.first, Self.content(first) == "---" else { return nil }
        return lines.indices.dropFirst().first { Self.content(lines[$0]) == "---" }
    }

    private var bodyStart: Int { frontMatterEnd.map { $0 + 1 } ?? 0 }

    private var firstSection: Int { (bodyStart..<lines.count).first { Self.isSection(lines[$0]) } ?? lines.count }

    private var titleLine: Int? {
        (bodyStart..<firstSection).first { Self.content(lines[$0]).hasPrefix("# ") }
    }

    private var statusLine: Int? {
        ((titleLine ?? bodyStart)..<firstSection).first { Self.content(lines[$0]).lowercased().hasPrefix("status:") }
    }

    private mutating func endLastLine(at index: Int) {
        if Self.lineBreak(lines[index]).isEmpty { lines[index] += "\n" }
    }

    static func content(_ line: String) -> String {
        var content = line
        while let last = content.last, last == "\n" || last == "\r" || last == "\r\n" { content.removeLast() }
        return content
    }

    static func lineBreak(_ line: String) -> String {
        String(line.dropFirst(content(line).count))
    }

    private static func isSection(_ line: String) -> Bool {
        content(line).hasPrefix("## ")
    }

    private static func value(of content: String) -> String? {
        content.firstIndex(of: ":").map { content[content.index(after: $0)...].trimmingCharacters(in: .whitespaces) }
    }

    /// `Label: value` or `Label:`. Not a field: no label, a label over 40 characters or starting like a list,
    /// quote or heading, or a colon followed by anything but a space (`10:30`, `https://`).
    static func field(_ content: String) -> (label: String, value: String)? {
        guard let colon = content.firstIndex(of: ":") else { return nil }
        let label = content[..<colon].trimmingCharacters(in: .whitespaces)
        let rest = content[content.index(after: colon)...]
        guard !label.isEmpty, label.count <= maxLabel, !"-*>#|`+".contains(label.first!),
              rest.isEmpty || rest.first == " " || rest.first == "\t"
        else { return nil }
        return (label, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func fieldLine(_ label: String, _ value: String) -> String {
        value.isEmpty ? "\(label):" : "\(label): \(value)"
    }
}

/// `Status: current`, or a past word with a date: `sold 2023-06-30`, `moved out …`, `left …`, `ended …`.
public enum CardStatus: Equatable, Sendable {
    case current
    /// The words as written and the date, when one reads.
    case past(String, Day?)

    init(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.lowercased() != "current" else {
            self = .current
            return
        }
        let words = trimmed.split(separator: " ").map(String.init)
        if let last = words.last, let day = Day(string: last) {
            self = .past(words.dropLast().joined(separator: " "), day)
        } else {
            self = .past(trimmed, nil)
        }
    }

    public var isCurrent: Bool { self == .current }

    public var text: String {
        switch self {
        case .current: "current"
        case .past(let words, let day): [words, day?.description].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " ")
        }
    }
}
