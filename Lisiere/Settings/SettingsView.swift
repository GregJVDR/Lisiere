import AppKit
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissions: PermissionCenter

    var body: some View {
        TabView {
            GeneralTab(store: store, permissions: permissions).tabItem { Label("Général", systemImage: "gearshape") }
            ZonesTab(store: store).tabItem { Label("Zones", systemImage: "rectangle.split.3x1") }
            ActionsTab(store: store).tabItem { Label("Actions", systemImage: "bolt") }
            HUDTab(store: store).tabItem { Label("Affichage", systemImage: "macwindow") }
            AdvancedTab(store: store, permissions: permissions).tabItem { Label("Avancé", systemImage: "wrench.and.screwdriver") }
        }
        .frame(width: 580, height: 540)
    }
}

/// Curseur avec sa valeur lisible à droite.
struct ValueSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: $value, in: range, step: step).labelsHidden().accessibilityLabel(title)
                Text(format(value)).monospacedDigit().foregroundStyle(.secondary).frame(width: 60, alignment: .trailing)
            }
        }
    }

    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) %" }
    static func milliseconds(_ value: Double) -> String { "\(Int((value * 1000).rounded())) ms" }
}

private struct GeneralTab: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissions: PermissionCenter
    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Activer Lisière", isOn: $store.settings.isEnabled)
                Toggle("Ouvrir au démarrage de la session", isOn: $launchesAtLogin)
                    .onChange(of: launchesAtLogin) { _, enabled in setLogin(enabled) }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }
            Section("Déclencheur") {
                Picker("Touche", selection: $store.settings.trigger.key) {
                    ForEach(TriggerKey.allCases) { Text($0.label).tag($0) }
                }
                Picker("Mode", selection: $store.settings.trigger.mode) {
                    ForEach(ActivationMode.allCases) { Text($0.label).tag($0) }
                }
                if store.settings.trigger.mode == .hold {
                    ValueSlider(title: "Délai d'activation", value: $store.settings.trigger.delay, range: 0...0.6, step: 0.02, format: ValueSlider.milliseconds)
                    ValueSlider(title: "Pause après une frappe", value: $store.settings.trigger.typingGuard, range: 0...1, step: 0.05, format: ValueSlider.milliseconds)
                    Text("Ces délais évitent d'activer la surface quand Option droite sert à écrire { [ | ou €.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Trackpad") {
                Picker("Trackpad utilisé", selection: $store.settings.trackpadID) {
                    Text("Tous").tag("")
                    ForEach(permissions.trackpads) { Text($0.name).tag(String($0.id)) }
                    if isTargetMissing { Text("Trackpad absent").tag(store.settings.trackpadID) }
                }
                Toggle("Retour haptique", isOn: $store.settings.haptics)
            }
        }
        .formStyle(.grouped)
    }

    private var isTargetMissing: Bool {
        !store.settings.trackpadID.isEmpty && !permissions.trackpads.contains { String($0.id) == store.settings.trackpadID }
    }

    private func setLogin(_ enabled: Bool) {
        guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try enabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchesAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct ZonesTab: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section { PadView(state: preview, width: 300).frame(maxWidth: .infinity).padding(.vertical, 6) }
            Section("Zones") {
                Toggle("Barre du haut", isOn: $store.settings.layout.topBarEnabled)
                Toggle("Bord gauche", isOn: $store.settings.layout.leftEdgeEnabled)
                Toggle("Bord droit", isOn: $store.settings.layout.rightEdgeEnabled)
                Toggle("Tracés au centre", isOn: $store.settings.layout.canvasEnabled)
                ValueSlider(title: "Hauteur de la barre", value: $store.settings.layout.topBarHeight, range: 0.1...0.4, step: 0.01, format: ValueSlider.percent)
                ValueSlider(title: "Largeur des bords", value: $store.settings.layout.edgeWidth, range: 0.05...0.25, step: 0.01, format: ValueSlider.percent)
            }
            Section("Sensibilité") {
                Picker("Curseurs", selection: $store.settings.sliderMode) {
                    ForEach(AppSettings.SliderMode.allCases) { Text($0.label).tag($0) }
                }
                if store.settings.sliderMode == .relative {
                    ValueSlider(title: "Vitesse", value: $store.settings.sliderSensitivity, range: 0.25...3, step: 0.05, format: ValueSlider.percent)
                }
                ValueSlider(title: "Tolérance des tracés", value: $store.settings.shapeTolerance, range: 0...1, step: 0.05, format: ValueSlider.percent)
            }
        }
        .formStyle(.grouped)
    }

    private var preview: HUDState {
        var state = HUDState()
        state.layout = store.settings.layout
        state.buttons = store.settings.buttons
        state.sliderRoles = [.left: store.settings.leftSlider, .right: store.settings.rightSlider]
        state.sliderValues = [.left: 0.6, .right: 0.4]
        return state
    }
}

private struct ActionsTab: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section("Bords") {
                rolePicker("Bord gauche", $store.settings.leftSlider)
                rolePicker("Bord droit", $store.settings.rightSlider)
            }
            Section("Barre du haut") {
                ForEach(Array(["Gauche", "Milieu", "Droite"].enumerated()), id: \.offset) { index, title in
                    BindingEditor(title: title, symbol: nil, binding: $store.settings.buttons[index])
                }
            }
            Section("Tracés au centre") {
                ForEach(GestureShape.allCases) { shape in
                    BindingEditor(title: shape.label, symbol: shape.symbol, binding: Binding(
                        get: { store.settings.action(for: shape) },
                        set: { store.settings.gestures[shape.rawValue] = $0 }
                    ))
                }
            }
        }
        .formStyle(.grouped)
    }

    private func rolePicker(_ title: String, _ selection: Binding<SliderRole>) -> some View {
        Picker(title, selection: selection) { ForEach(SliderRole.allCases) { Text($0.label).tag($0) } }
    }
}

private struct BindingEditor: View {
    let title: String
    let symbol: String?
    @Binding var binding: ActionBinding

    var body: some View {
        Picker(selection: $binding.kind) {
            ForEach(ActionKind.allCases) { Text($0.label).tag($0) }
        } label: {
            if let symbol { Label(title, systemImage: symbol) } else { Text(title) }
        }
        switch binding.kind {
        case .openApp:
            LabeledContent("App") {
                Button(binding.argument.isEmpty ? "Choisir…" : binding.title) { chooseApp() }
            }
        case .runShortcut: TextField("Nom du raccourci", text: $binding.argument)
        case .keystroke: LabeledContent("Combinaison") { KeystrokeRecorder(binding: $binding) }
        default: EmptyView()
        }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url { binding.argument = url.path }
    }
}

private struct KeystrokeRecorder: View {
    @Binding var binding: ActionBinding
    @State private var monitor: Any?

    var body: some View {
        Button(monitor != nil ? "Tapez la combinaison…" : binding.keyLabel.isEmpty ? "Enregistrer…" : binding.keyLabel) {
            monitor == nil ? record() : stop()
        }
        .onDisappear(perform: stop)
    }

    private func record() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift, .function])
            binding.keyCode = event.keyCode
            binding.modifiers = UInt64(modifiers.rawValue)
            binding.keyLabel = Self.label(event, modifiers)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private static func label(_ event: NSEvent, _ modifiers: NSEvent.ModifierFlags) -> String {
        let symbols: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let special: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "Espace", 51: "⌫", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        let key = special[event.keyCode] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "Touche \(event.keyCode)"
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + key
    }
}

private struct HUDTab: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Toggle("Afficher l'overlay", isOn: $store.settings.hud.enabled)
            if store.settings.hud.enabled {
                Toggle("Montrer le trackpad miniature", isOn: $store.settings.hud.showsPad)
                Picker("Position", selection: $store.settings.hud.position) {
                    ForEach(AppSettings.HUDPosition.allCases) { Text($0.label).tag($0) }
                }
                ValueSlider(title: "Taille", value: $store.settings.hud.scale, range: 0.6...1.6, step: 0.05, format: ValueSlider.percent)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AdvancedTab: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissions: PermissionCenter
    @State private var error: String?
    @State private var confirmsReset = false

    var body: some View {
        Form {
            Section("Permissions") { PermissionRows(permissions: permissions).padding(.vertical, 4) }
            Section("Réglages en JSON") {
                HStack {
                    Button("Importer…", action: importFile)
                    Button("Exporter…", action: exportFile)
                    Spacer()
                    Button("Réinitialiser…", role: .destructive) { confirmsReset = true }
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Remettre tous les réglages par défaut ?", isPresented: $confirmsReset) {
            Button("Réinitialiser", role: .destructive) { store.reset() }
        }
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        attempt { try store.importJSON(from: url) }
    }

    private func exportFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "lisiere.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        attempt { try store.exportJSON(to: url) }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work(); error = nil } catch { self.error = error.localizedDescription }
    }
}
