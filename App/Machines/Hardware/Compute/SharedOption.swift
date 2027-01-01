nonisolated extension OptionEntry {
    /// For one of several things that Proxmox writes in the same place: `balloon` says how far memory may go down, and whether there is a balloon at all.
    init(_ name: String, in option: String, _ title: String, _ symbol: String, keywords: String = "") {
        (id, self.option) = ("\(option).\(name)", option)
        (self.title, self.symbol, self.keywords) = (title, symbol, keywords)
        isSame = { $0[option] == $1[option] }
    }
}
