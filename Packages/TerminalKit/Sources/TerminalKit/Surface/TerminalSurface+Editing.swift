import AppKit

/// The commands of the Edit menu, for a text that can be read and typed but not changed.
extension TerminalSurface: NSUserInterfaceValidations {
    @objc func copy(_ sender: Any?) {
        guard let text = terminal.selectedText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        terminal.paste(text)
    }

    @objc private func open(_ sender: NSMenuItem) {
        if let link = sender.representedObject as? URL { NSWorkspace.shared.open(link) }
    }

    override func selectAll(_ sender: Any?) { terminal.select(Selection(everythingIn: screen)) }

    func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        switch item.action {
        case #selector(copy(_:)): terminal.hasSelection
        case #selector(paste(_:)): NSPasteboard.general.availableType(from: [.string]) != nil
        default: true
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        window?.makeFirstResponder(self)
        let menu = NSMenu()
        if let link = screen.link(at: place(at: event.locationInWindow, .words)) {
            let item = menu.addItem(withTitle: "Ouvrir \(link.host() ?? "le lien")", action: #selector(open(_:)), keyEquivalent: "")
            item.representedObject = link
            item.toolTip = link.absoluteString
            menu.addItem(.separator())
        }
        menu.addItem(withTitle: "Copier", action: #selector(copy(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Coller", action: #selector(paste(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Tout sélectionner", action: #selector(selectAll(_:)), keyEquivalent: "")
        return menu
    }
}
