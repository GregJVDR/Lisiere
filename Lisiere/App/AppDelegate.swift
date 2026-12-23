import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore()
    private let permissions = PermissionCenter()
    private let session = ControlSession()
    private let hud = HUDController()
    private let nowPlaying = NowPlayingObserver()
    private var status: StatusItemController!
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if !DEBUG
        closeOtherCopies()
        #endif
        status = StatusItemController(store: store, permissions: permissions)
        status.hasUsableTrackpad = { [weak self] in self?.session.reader.hasUsableTrackpad ?? false }
        status.onOpenSettings = { [weak self] in self?.showSettings() }
        status.onOpenOnboarding = { [weak self] in self?.showOnboarding() }

        session.onHUD = { [weak self] in self?.hud.update($0) }
        session.onActiveChanged = { [weak self] in self?.status.refresh(isActive: $0) }
        nowPlaying.onChange = { [weak self] in self?.session.setNowPlaying($0) }
        nowPlaying.start()

        store.onChange = { [weak self] in self?.apply($0) }
        apply(store.settings)

        session.reader.onDevicesChanged = { [weak self] in self?.permissions.setTrackpads($0) }
        session.reader.start()
        permissions.touchProbe = { [weak self] in self?.session.reader.hasReceivedFrames ?? false }
        permissions.updateInputs = { [weak self] allowed in
            guard let session = self?.session else { return false }
            if allowed { return session.startInputs() }
            session.stopInputs()
            return false
        }
        permissions.onStatusChanged = { [weak self] in self?.status.refresh(isActive: false) }
        permissions.refresh()
        permissions.startPolling()
        observeSleep()

        // `-skipOnboarding YES` : lancement silencieux, pour les mesures automatisées.
        if !permissions.accessibility, !UserDefaults.standard.bool(forKey: "skipOnboarding") { showOnboarding() }
    }

    /// Deux copies ouvertes écouteraient la touche en double : la dernière lancée remplace l'autre.
    private func closeOtherCopies() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        for other in NSRunningApplication.runningApplications(withBundleIdentifier: id) where other != .current { other.terminate() }
    }

    func applicationWillTerminate(_ notification: Notification) { session.shutdown() }

    /// Rouvrir l'app depuis le Finder montre les réglages, utile si l'icône est masquée par l'encoche.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    private func apply(_ settings: AppSettings) {
        session.apply(settings)
        hud.apply(settings.hud)
        status.refresh(isActive: false)
    }

    private func observeSleep() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.session.interrupt() }
        }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.session.reader.scheduleRescan(after: 2)
        }
    }

    // MARK: Fenêtres

    private func showSettings() {
        if settingsWindow == nil {
            settingsWindow = makeWindow(title: "Réglages de Lisière", SettingsView(store: store, permissions: permissions))
        }
        present(settingsWindow)
    }

    private func showOnboarding() {
        if onboardingWindow == nil {
            onboardingWindow = makeWindow(title: "Bienvenue dans Lisière", OnboardingView(permissions: permissions, store: store) { [weak self] in
                self?.onboardingWindow?.close()
            })
        }
        present(onboardingWindow)
    }

    private func makeWindow(title: String, _ view: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = title
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
