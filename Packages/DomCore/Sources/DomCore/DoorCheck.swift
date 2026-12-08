import Foundation

/// What the doors do with the letters already read, pure: how many letters each door lets in with its parents' doors,
/// where two doors at one level fit the same letters, a door whose folder is gone, and what `DoorLogic` finds: a door
/// that never fires or never fits. Run it off the main actor.
public struct DoorCheck: Sendable {
    /// A letter as the doors see it after its reading: its text, the card section its number links to and the reading.
    public struct Letter: Sendable {
        public let id: DocumentID
        let text: String
        let number: NumberSlot?
        let answer: DoorWalk.Answer

        public init(id: DocumentID, text: String, number: NumberSlot?, answer: DoorWalk.Answer) {
            self.id = id
            self.text = text
            self.number = number
            self.answer = answer
        }

        /// From the letter's details and saved text (empty when there is none).
        public init(details: DocumentDetails, text: String?) {
            let number = details.accountNumber.flatMap { number -> NumberSlot? in
                guard let card = number.card, let slot = number.slot else { return nil }
                return NumberSlot(card: card, topFolder: "", slot: slot, field: number.field ?? "")
            }
            self.init(
                id: details.id, text: text ?? "", number: number,
                answer: DoorWalk.Answer(
                    sender: details.sender, senderFull: details.senderFull, addressee: details.addressee, type: details.type,
                    amount: details.amount, payment: details.payment
                )
            )
        }
    }

    public enum Flag: Equatable, Sendable {
        /// Another door at the same level fits some of the same letters; `wins` when this door is the one taken.
        case overlap(with: SortingRule, letters: [DocumentID], wins: Bool)
        /// The door's folder isn't on disk and isn't a topic on the list. `skipped` when its top folder is gone too.
        case folderGone(FolderPath, skipped: Bool)
        /// A door ranked before it at the same level fits every letter this one fits (`DoorLogic.shadow`).
        case neverFires(by: SortingRule)
        /// Every door of this folder above it lets in no letter this one fits (`DoorLogic.contradiction`).
        case contradiction(FolderPath, DoorLogic.Exclusion?)
    }

    public struct Result: Equatable, Sendable {
        /// The letters the door lets in with its parents' doors, in the order they were given.
        public var letters: [DocumentID] = []
        public var flags: [Flag] = []

        public init(letters: [DocumentID] = [], flags: [Flag] = []) {
            self.letters = letters
            self.flags = flags
        }

        public var count: Int { letters.count }
    }

    /// The owner's doors and the card doors.
    public let doors: [SortingRule]
    let folders: [String]
    let topics: TopicList
    public let letters: [Letter]

    public init(rules: SortingRules, cardDoors: [SortingRule], folders: [String], topics: TopicList, letters: [Letter]) {
        doors = rules.rules + cardDoors
        self.folders = folders
        self.topics = topics
        self.letters = letters
    }

    /// The read letters (filed or ready in Inbox) with their saved texts.
    public static func letters(items: [LibraryItem], text: (DocumentID) -> String?) -> [Letter] {
        items.compactMap { item in
            guard let details = item.details, item.status == .filed || item.status == .ready else { return nil }
            return Letter(details: details, text: text(details.id))
        }
    }

    /// Every door, by id.
    public func checkAll() -> [String: Result] {
        var memo: [String: Set<Int>] = [:]
        return Dictionary(doors.map { ($0.id, result(for: $0, among: doors, memo: &memo)) }) { first, _ in first }
    }

    /// One door, also one not saved yet: it takes the place of the door with its id.
    public func check(_ door: SortingRule) -> Result {
        var memo: [String: Set<Int>] = [:]
        return result(for: door, among: doors.filter { $0.id != door.id } + [door], memo: &memo)
    }

    private func result(for door: SortingRule, among all: [SortingRule], memo: inout [String: Set<Int>]) -> Result {
        guard door.isTopOnDisk(folders) else { return Result(flags: [.folderGone(door.folder, skipped: true)]) }
        let live = all.filter { $0.isTopOnDisk(folders) }
        var flags: [Flag] = []
        let path = door.folder.matched(in: folders)
        if !folders.contains(path.path), !topics.isOnList(path, folders: folders) { flags.append(.folderGone(door.folder, skipped: false)) }
        let mine = admitted(door, among: live, memo: &memo)
        if let shadow = DoorLogic.shadow(of: door, among: live) { flags.append(.neverFires(by: shadow)) }
        if let (folder, exclusion) = DoorLogic.contradiction(of: door, among: live) { flags.append(.contradiction(folder, exclusion)) }
        let level = Self.key(DoorLogic.levelParent(of: door, among: live))
        let rivals = live.filter { other in
            other.id != door.id && Self.key(other.folder) != Self.key(door.folder)
                && Self.key(DoorLogic.levelParent(of: other, among: live)) == level
        }
        for other in rivals.sorted(by: SortingRule.ranks) {
            let both = mine.intersection(admitted(other, among: live, memo: &memo))
            guard !both.isEmpty else { continue }
            flags.append(.overlap(with: other, letters: both.sorted().map { letters[$0].id }, wins: SortingRule.ranks(door, before: other)))
        }
        return Result(letters: mine.sorted().map { letters[$0].id }, flags: flags)
    }

    /// The letters the door fits and every folder above it with doors lets in through one of them.
    private func admitted(_ door: SortingRule, among all: [SortingRule], memo: inout [String: Set<Int>]) -> Set<Int> {
        var set = fits(door, memo: &memo)
        for depth in stride(from: door.folder.depth - 1, through: 1, by: -1) where !set.isEmpty {
            let above = Self.key(door.folder.prefix(depth))
            let own = all.filter { $0.folder.depth == depth && Self.key($0.folder) == above }
            guard !own.isEmpty else { continue }
            set.formIntersection(own.reduce(into: Set<Int>()) { $0.formUnion(fits($1, memo: &memo)) })
        }
        return set
    }

    private func fits(_ door: SortingRule, memo: inout [String: Set<Int>]) -> Set<Int> {
        if let known = memo[door.id] { return known }
        let found = Set(letters.indices.filter { letters[$0].fits(door) })
        memo[door.id] = found
        return found
    }

    private static func key(_ folder: FolderPath?) -> String {
        folder?.path.lowercased() ?? ""
    }
}

extension DoorCheck.Letter {
    func fits(_ door: SortingRule) -> Bool {
        door.fit(text: text, number: number, answer: answer) == .yes
    }
}

extension DoorCheck.Flag {
    /// "Both ‘From Kestrel’ and ‘Has 40112993’ fit 3 letters. ‘Has 40112993’ wins." for the door `door`.
    /// A rule's summary, with its folder when `other` reads the same.
    private static func name(_ rule: SortingRule, beside other: SortingRule) -> String {
        rule.summary == other.summary ? "\(rule.summary) → \(rule.folder.display)" : rule.summary
    }

    public func message(for door: SortingRule) -> String {
        switch self {
        case .overlap(let other, let letters, let wins):
            let count = letters.count == 1 ? "1 letter" : "\(letters.count) letters"
            let name = { (rule: SortingRule) in Self.name(rule, beside: rule.id == door.id ? other : door) }
            return "Both ‘\(name(door))’ and ‘\(name(other))’ fit \(count). ‘\(name(wins ? door : other))’ wins."
        case .folderGone(let folder, let skipped):
            return skipped
                ? "The folder \(folder.display) is gone; this rule is skipped."
                : "The folder \(folder.display) is gone. Filing a letter here makes it again."
        case .neverFires(let other):
            return "Never used: ‘\(Self.name(other, beside: door))’ comes first and fits every letter this rule fits."
        case .contradiction(let folder, let exclusion):
            return switch exclusion {
            case .payment(.paid): "Never fits: \(folder.display) only lets in letters marked Paid."
            case .payment(.toPay): "Never fits: \(folder.display) only lets in letters to pay."
            case .payment(.none): "Never fits: \(folder.display) only lets in letters with nothing to pay."
            case .amount(let bound): "Never fits: \(folder.display) only lets in amounts \(bound.side == .over ? "over" : "under") \(bound.amount.text)."
            case nil: "Never fits: no rule on \(folder.display) lets in letters like this."
            }
        }
    }
}

extension DoorCheck.Result {
    /// "Fits this letter and 4 you already have.", "Fits 11 letters you have.", "Fits no letters you have yet."
    public func fitsLine(including letter: DocumentID?) -> String {
        if let letter, letters.contains(letter) {
            let others = count - 1
            return others == 0 ? "Fits this letter." : "Fits this letter and \(others) you already have."
        }
        switch count {
        case 0: return "Fits no letters you have yet."
        case 1: return "Fits 1 letter you have."
        default: return "Fits \(count) letters you have."
        }
    }
}
