import Foundation

/// What something can be found by.
nonisolated struct SearchText {
    fileprivate let title: [Substring]
    /// What else people call it: « ram » for the memory.
    fileprivate let otherNames: [[Substring]]
    /// What Proxmox calls it: `onboot` for « Démarrer avec le serveur ».
    fileprivate let name: [Substring]
    fileprivate let titleWords: [Substring]
    fileprivate let keywords: [Substring]
    /// What it belongs to: « éteindre home-lab » is « éteindre », and « home-lab » alone is not.
    fileprivate let owner: [Substring]

    init(title: String, otherNames: [String] = [], name: String = "", keywords: String = "", owner: String = "") {
        self.title = Spoken.tellingWords(title)
        self.otherNames = otherNames.map(Spoken.tellingWords)
        self.name = Spoken.words(name)
        titleWords = Spoken.words(title)
        self.keywords = Spoken.words(keywords)
        self.owner = Spoken.words(owner)
    }
}

/// How closely something answers what is typed, the closest first.
nonisolated struct SearchMatch: Comparable {
    /// Words typed that it knows nothing of. « Ajouter de la ram » is about the memory all the same.
    let missing: Int
    let closeness: Closeness

    enum Closeness: Int, Comparable {
        /// `local` for `local`, before `local-lvm`.
        case wholeTitle
        /// « ram » is the memory before it is « RAM chiffrée ».
        case wholeOtherName
        case startOfTitle
        case startOfWord
        case startOfOtherName
        case name
        case keyword

        static func < (one: Self, other: Self) -> Bool { one.rawValue < other.rawValue }
    }

    static func < (one: Self, other: Self) -> Bool { (one.missing, one.closeness) < (other.missing, other.closeness) }

    /// `nil` when what is typed has nothing to do with it.
    init?(_ query: String, in text: SearchText) {
        let typed = Spoken.tellingWords(query)
        let withoutOwner = typed.filter { word in !text.owner.contains { $0.hasPrefix(word) } }
        guard let best = [typed, withoutOwner].compactMap({ Self(words: $0, in: text) }).min() else { return nil }
        self = best
    }

    private init?(words typed: [Substring], in text: SearchText) {
        if let closeness = Self.closeness(of: typed, in: text) {
            (missing, self.closeness) = (0, closeness)
            return
        }
        // Each word may be found in its own place. The least telling one decides.
        let found = typed.compactMap { word in Self.closeness(of: word, in: text).map { (word, $0) } }
        guard let weakest = found.map(\.1).max() else { return nil }
        missing = typed.count - found.count
        closeness = Self.closeness(of: found.map(\.0), in: text) ?? weakest
        // Half of a sentence has to name the thing: anything less is a coincidence.
        if missing > 0, closeness > .startOfWord { return nil }
    }

    /// Of the words together, in their order.
    private static func closeness(of words: [Substring], in text: SearchText) -> Closeness? {
        guard !words.isEmpty else { return nil }
        func starts(_ name: [Substring]) -> Bool { name.joined(separator: " ").hasPrefix(words.joined(separator: " ")) }
        if text.title == words { return .wholeTitle }
        if text.otherNames.contains(words) { return .wholeOtherName }
        if starts(text.title) { return .startOfTitle }
        return text.otherNames.contains(where: starts) ? .startOfOtherName : nil
    }

    private static func closeness(of word: Substring, in text: SearchText) -> Closeness? {
        // One or two letters are in the middle of everything.
        let isShort = word.count < 3
        if text.titleWords.contains(where: { $0.hasPrefix(word) }) { return .startOfWord }
        if text.name.contains(where: { isShort ? $0.hasPrefix(word) : $0.contains(word) }) { return .name }
        if (text.keywords + text.otherNames.flatMap(\.self)).contains(where: { isShort ? $0 == word : $0.hasPrefix(word) }) { return .keyword }
        return nil
    }
}

nonisolated extension Sequence {
    /// The best match first. What matches equally well stays in order.
    func ranked(by match: (Element) -> SearchMatch?) -> [(element: Element, match: SearchMatch)] {
        let found = enumerated()
            .compactMap { offset, element in match(element).map { (offset, element, $0) } }
            .sorted { ($0.2, $0.0) < ($1.2, $1.0) }
        guard let best = found.first?.2 else { return [] }
        // Next to a whole match, half ones are noise. Without any, only the closest are worth showing.
        return found.prefix { best.missing == 0 ? $0.2.missing == 0 : $0.2 == best }.map { ($0.1, $0.2) }
    }
}

/// Words as they are typed rather than as they are written.
private nonisolated enum Spoken {
    /// `Cœurs` is `coeurs`, `d’ensemble` is `d` and `ensemble`.
    static func words(_ text: String) -> [Substring] {
        text.replacing("œ", with: "oe").replacing("Œ", with: "oe")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .french)
            .split { !$0.isLetter && !$0.isNumber }
    }

    /// « Supprimer la machine » asks for one thing. Unless there is nothing but little words.
    static func tellingWords(_ text: String) -> [Substring] {
        let words = words(text)
        let telling = words.filter { !little.contains($0) }
        return telling.isEmpty ? words : telling
    }

    private static let little: Set<Substring> = [
        "a", "au", "aux", "cette", "d", "de", "des", "du", "en", "et", "l", "la", "le", "les", "ma", "machine", "mon", "sur", "un", "une",
    ]
}
