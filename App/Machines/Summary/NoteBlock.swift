import Foundation

/// One paragraph, title, item or piece of code of a Markdown text. `Text` only draws what is inside a line.
nonisolated struct NoteBlock: Identifiable, Equatable {
    enum Kind: Equatable {
        case title(level: Int)
        case paragraph
        /// `•` or `2.`
        case item(marker: String, depth: Int)
        case quote
        case code
        /// The cells of one line of a table.
        case row(isHeading: Bool)
        case pause
    }

    let id: Int
    let kind: Kind
    /// Several for a line of a table, one otherwise.
    private(set) var texts: [AttributedString]

    /// Reads Markdown, and the HTML people paste in it.
    static func blocks(of source: String) -> [NoteBlock] {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        guard let parsed = try? AttributedString(markdown: NoteMarkup.markdown(from: source), options: options) else {
            return [NoteBlock(id: 0, kind: .paragraph, texts: [AttributedString(source)])]
        }
        var blocks: [NoteBlock] = []
        // The parts of a text that share a block share its identity.
        var cell: Int?
        for run in parsed.runs {
            let text = readable(parsed[run.range], as: run.inlinePresentationIntent)
            // Something like `<adresse>` alone on its line belongs to no block.
            let intents = run.presentationIntent?.components ?? []
            let inner = intents.first?.identity ?? -blocks.count - 1
            let identity = intents.first(where: \.isTableLine)?.identity ?? inner
            if let last = blocks.indices.last, blocks[last].id == identity {
                if cell == inner { blocks[last].texts[blocks[last].texts.count - 1] += text } else { blocks[last].texts.append(text) }
            } else {
                blocks.append(NoteBlock(id: identity, kind: Kind(intents.map(\.kind)), texts: [text]))
            }
            cell = inner
        }
        return blocks.map { block in
            NoteBlock(id: block.id, kind: block.kind, texts: block.texts.map { block.kind == .code ? $0.trimmed : $0.linked })
        }
    }

    /// Enough of a long note to know what it is about.
    static func opening(of blocks: [NoteBlock]) -> ArraySlice<NoteBlock> {
        var length = 0
        let end = blocks.firstIndex { block in
            defer { length += block.texts.reduce(60) { $0 + $1.characters.count } }
            return length > 520
        }
        return blocks[..<(end ?? blocks.endIndex)]
    }

    /// Lines stay as they were typed, and what is stressed is not slanted.
    private static func readable(_ run: AttributedSubstring, as intent: InlinePresentationIntent?) -> AttributedString {
        guard var intent else { return AttributedString(run) }
        if intent.contains(.softBreak) { return AttributedString("\n") }
        if intent.contains(.emphasized) {
            intent.remove(.emphasized)
            intent.insert(.stronglyEmphasized)
        }
        var text = AttributedString(run)
        text.inlinePresentationIntent = intent
        return text
    }
}

nonisolated extension NoteBlock.Kind {
    /// From the innermost to the outermost.
    fileprivate init(_ kinds: [PresentationIntent.Kind]) {
        let depth = kinds.count { $0.isList } - 1
        for (index, kind) in kinds.enumerated() {
            switch kind {
            case .header(let level): self = .title(level: level)
            case .codeBlock: self = .code
            case .thematicBreak: self = .pause
            case .tableHeaderRow: self = .row(isHeading: true)
            case .tableRow: self = .row(isHeading: false)
            case .blockQuote: self = .quote
            case .listItem(let ordinal):
                let isOrdered = kinds.indices.contains(index + 1) && kinds[index + 1] == .orderedList
                self = .item(marker: isOrdered ? "\(ordinal)." : "•", depth: depth)
            default: continue
            }
            return
        }
        self = .paragraph
    }
}

nonisolated extension PresentationIntent.IntentType {
    fileprivate var isTableLine: Bool {
        switch kind {
        case .tableHeaderRow, .tableRow: true
        default: false
        }
    }
}

nonisolated extension PresentationIntent.Kind {
    fileprivate var isList: Bool { self == .orderedList || self == .unorderedList }
}

nonisolated extension AttributedString {
    fileprivate var trimmed: AttributedString {
        var text = self
        while let last = text.characters.last, last.isNewline { text.characters.removeLast() }
        return text
    }

    /// Markdown only sees an address that starts with `https://` or `www.`: a note often just says `accueil.example.com`.
    fileprivate var linked: AttributedString {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return self }
        var text = self
        let plain = String(characters)
        for match in detector.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) {
            guard let url = match.url, let found = Range(match.range, in: plain) else { continue }
            let start = text.characters.index(text.startIndex, offsetBy: plain.distance(from: plain.startIndex, to: found.lowerBound))
            let end = text.characters.index(start, offsetBy: plain.distance(from: found.lowerBound, to: found.upperBound))
            if text[start..<end].runs.allSatisfy({ $0.link == nil }) { text[start..<end].link = url }
        }
        return text
    }
}
