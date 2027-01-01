/// How the tags of machines look, and who may put them.
extension ServerOptions {
    /// `nil` in the web interface for its usual one: a small disc.
    public enum TagShape: String, CaseIterable, Hashable, Sendable { case circle, dense, full, none }

    public var tagShape: TagShape { get { self["tag-style", "shape"].flatMap(TagShape.init) ?? .circle } set { self["tag-style", "shape"] = newValue == .circle ? nil : newValue.rawValue } }

    /// Otherwise in the order they were put.
    public var sortsTags: Bool { get { self["tag-style", "ordering"] != "config" } set { self["tag-style", "ordering"] = newValue ? nil : "config" } }

    /// Whether `Web` and `web` are two tags.
    public var tellsTagCase: Bool { get { self["tag-style", "case-sensitive"] == "1" } set { self["tag-style", "case-sensitive"] = newValue ? "1" : nil } }

    /// The colour of a tag that has one of its own.
    public struct TagColor: Hashable, Sendable, Identifiable {
        public var tag: String
        /// `f2682a`, six digits of red, green and blue.
        public var ground: String
        /// `nil` for black or white, whichever is easier to read.
        public var ink: String?
        public var id: String { tag }

        public init(tag: String, ground: String, ink: String? = nil) { (self.tag, self.ground, self.ink) = (tag, ground, ink) }
    }

    /// `web:f2682a;base:1f6feb:ffffff`
    public var tagColors: [TagColor] {
        get {
            (self["tag-style", "color-map"] ?? "").split(separator: ";").compactMap { entry in
                let parts = entry.split(separator: ":").map(String.init)
                return parts.count > 1 ? TagColor(tag: parts[0], ground: parts[1].lowercased(), ink: parts.count > 2 ? parts[2].lowercased() : nil) : nil
            }
        }
        set { self["tag-style", "color-map"] = newValue.isEmpty ? nil : newValue.map { [$0.tag, $0.ground, $0.ink].compactMap(\.self).joined(separator: ":") }.joined(separator: ";") }
    }

    /// Which tags somebody who does not run the server may put on a machine.
    public enum TagFreedom: String, CaseIterable, Hashable, Sendable {
        case any = "free"
        /// Those that are on a machine already, and those of the list.
        case existing
        case list
        case none
    }

    public var tagFreedom: TagFreedom { get { self["user-tag-access", "user-allow"].flatMap(TagFreedom.init) ?? .any } set { self["user-tag-access", "user-allow"] = newValue == .any ? nil : newValue.rawValue } }

    public var allowedTags: [String] {
        get { (self["user-tag-access", "user-allow-list"] ?? "").split(separator: ";").map(String.init) }
        set { self["user-tag-access", "user-allow-list"] = newValue.isEmpty ? nil : newValue.joined(separator: ";") }
    }

    /// Those that only who runs the server may put or take off.
    public var reservedTags: [String] {
        get { (self["registered-tags"] ?? "").split(separator: ";").map(String.init) }
        set { self["registered-tags"] = newValue.isEmpty ? nil : newValue.joined(separator: ";") }
    }
}
