import Foundation

/// The scripts people install containers with leave notes made of HTML. This keeps what they say.
nonisolated enum NoteMarkup {
    /// Turns the HTML that means something into Markdown, and drops the rest with its pictures.
    /// Only what is really HTML: `<adresse>` in a note stays there.
    static func markdown(from source: String) -> String {
        guard source.contains(tag) else { return source }
        let text = source
            .replacing(/<!--.*?-->|<(script|style|svg)\b.*?<\/\1>|<img\b[^>]*>/.ignoresCase().dotMatchesNewlines(), with: "")
            .replacing(/<a\b[^>]*?href\s*=\s*["']([^"']*)["'][^>]*>(.*?)<\/a>/.ignoresCase().dotMatchesNewlines()) { link in
                let title = String(link.2).replacing(tag, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                // Nothing is left of a picture that led somewhere.
                return title.isEmpty ? "" : "[\(title)](<\(link.1)>)"
            }
            .replacing(/<h([1-6])\b[^>]*>/.ignoresCase()) { "\n\n\(String(repeating: "#", count: Int($0.1) ?? 1)) " }
            .replacing(/<li\b[^>]*>/.ignoresCase(), with: "\n- ")
            .replacing(/<br\b[^>]*>/.ignoresCase(), with: "\n")
            .replacing(/<\/?(b|strong)\b[^>]*>/.ignoresCase(), with: "**")
            .replacing(/<\/?code\b[^>]*>/.ignoresCase(), with: "`")
            .replacing(/<\/?(p|div|h[1-6]|ul|ol|table|tr|center|blockquote)\b[^>]*>/.ignoresCase(), with: "\n\n")
            .replacing(tag, with: "")
        // Indented the way HTML is, it would read as code.
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.joined(separator: "\n").replacing(/\n{3,}/, with: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static var tag: some RegexComponent {
        /<\/?(a|abbr|b|big|blockquote|br|center|code|div|em|font|h[1-6]|hr|i|img|li|ol|p|pre|s|small|span|strike|strong|sub|sup|table|tbody|td|tfoot|th|thead|tr|u|ul)\b[^>]*>/
            .ignoresCase()
    }
}
