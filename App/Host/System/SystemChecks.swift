import ProxmoxKit

/// What is typed on the page of the system, looked at before Proxmox sees it.
nonisolated enum SystemChecks {
    static func mail(_ text: String) -> TypingCheck {
        text.isEmpty ? .empty : text.wholeMatch(of: /[^\s@]+@[^\s@]+/) != nil ? .valid : .unfinished("Une adresse complète, comme moi@example.org")
    }

    static func proxy(_ text: String) -> TypingCheck {
        text.isEmpty ? .empty : text.wholeMatch(of: /https?:\/\/[^\s\/]+\/?/) != nil ? .valid : .unfinished("Une adresse complète, comme http://proxy.lan:3128")
    }

    static func nameServer(_ text: String) -> TypingCheck { (text.contains(":") ? IPVersion.six : .four).check(host: text) }

    static func domain(_ text: String) -> TypingCheck { text.isEmpty ? .empty : TypingCheck(flaw: TypedText.hostName(text) == nil ? "Lettres, chiffres, tirets et points" : nil) }

    /// `10.0.0.0/24`: a whole network, so its own address is the right one.
    static func network(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        let halves = text.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard nameServer(halves[0]) == .valid else { return .unfinished("Une adresse et sa taille, comme 10.0.0.0/24") }
        return halves.count == 2 && Int(halves[1]).map { (8...(text.contains(":") ? 128 : 32)).contains($0) } == true ? .valid : .unfinished("Il manque la taille, comme /24")
    }

    /// What the addresses of network cards start with: one to three pairs, of which the first says that it is for one card.
    static func cardPrefix(_ text: String) -> TypingCheck {
        let expected = "Une à trois paires, comme BC:24:11"
        if text.isEmpty { return .empty }
        guard text.wholeMatch(of: /[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){0,2}/) != nil else { return text.wholeMatch(of: /[0-9A-Fa-f:]{0,8}/) != nil ? .unfinished(expected) : .wrong(expected) }
        return Int(text.prefix(2), radix: 16).map { $0.isMultiple(of: 2) } == true ? .valid : .wrong("Le deuxième caractère doit être 0, 2, 4, 6, 8, A, C ou E")
    }

    static func subscriptionKey(_ text: String) -> TypingCheck {
        if text.isEmpty { return .empty }
        if HostSubscription.isKey(text) { return .valid }
        let isBeginning = text.wholeMatch(of: /p(v(e([1248]([cbsp](-[0-9a-f]{0,9})?)?)?)?)?/) != nil
        return isBeginning ? .unfinished("Elle a seize caractères") : .wrong("Une clé de Proxmox VE ressemble à pve1c-0123456789")
    }
}
