import AppKit

final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let store: SettingsStore
    private let permissions: PermissionCenter
    var hasUsableTrackpad: () -> Bool = { true }
    var onOpenSettings: () -> Void = {}
    var onOpenOnboarding: () -> Void = {}

    init(store: SettingsStore, permissions: PermissionCenter) {
        self.store = store
        self.permissions = permissions
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh(isActive: false)
    }

    func refresh(isActive: Bool) {
        let isUsable = store.settings.isEnabled && permissions.inputsRunning
        let image = NSImage(systemSymbolName: isActive ? "hand.draw.fill" : "hand.draw", accessibilityDescription: "Lisière")
        image?.isTemplate = true
        item.button?.image = image
        item.button?.appearsDisabled = !isUsable
        item.button?.toolTip = permissions.inputsRunning ? "Lisière" : "Lisière : permissions à compléter"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        permissions.refresh()
        menu.removeAllItems()
        add(to: menu, "Activer Lisière", #selector(toggleEnabled), state: store.settings.isEnabled)
        menu.addItem(.separator())

        if permissions.inputsRunning, !hasUsableTrackpad() {
            menu.addItem(withTitle: "En pause : aucun trackpad accessible (capot fermé ?)", action: nil, keyEquivalent: "")
        } else if permissions.inputsRunning {
            menu.addItem(withTitle: "Prêt : \(store.settings.trigger.key.label)", action: nil, keyEquivalent: "")
        } else {
            let warning = add(to: menu, "Permissions à compléter…", #selector(openOnboarding))
            warning.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
        }

        let trackpads = NSMenuItem(title: "Trackpad", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        add(to: submenu, "Tous", #selector(selectTrackpad), state: store.settings.trackpadID.isEmpty).representedObject = ""
        for trackpad in permissions.trackpads {
            let id = String(trackpad.id)
            add(to: submenu, trackpad.name, #selector(selectTrackpad), state: store.settings.trackpadID == id).representedObject = id
        }
        trackpads.submenu = submenu
        menu.addItem(trackpads)

        menu.addItem(.separator())
        add(to: menu, "Réglages…", #selector(openSettings), key: ",")
        add(to: menu, "Assistant de permissions…", #selector(openOnboarding))
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter Lisière", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ action: Selector, key: String = "", state: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.state = state ? .on : .off
        menu.addItem(item)
        return item
    }

    @objc private func toggleEnabled() { store.settings.isEnabled.toggle() }
    @objc private func selectTrackpad(_ sender: NSMenuItem) { store.settings.trackpadID = sender.representedObject as? String ?? "" }
    @objc private func openSettings() { onOpenSettings() }
    @objc private func openOnboarding() { onOpenOnboarding() }
}
