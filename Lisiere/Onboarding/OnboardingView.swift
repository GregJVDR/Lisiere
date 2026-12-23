import SwiftUI

struct PermissionRows: View {
    @ObservedObject var permissions: PermissionCenter

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            row(
                title: "Accessibilité", badge: "Obligatoire", granted: permissions.accessibility, kind: .accessibility,
                text: "Détecter la touche, figer le pointeur pendant un geste et envoyer les touches média."
            )
            row(
                title: "Surveillance de l'entrée", badge: "Si nécessaire", granted: permissions.inputMonitoring, kind: .inputMonitoring,
                text: "À accorder si la touche n'est pas détectée alors que l'Accessibilité est active."
            )
            if permissions.accessibility, !permissions.inputsRunning {
                HStack {
                    Label("macOS refuse encore l'écoute du clavier. Accordez aussi la surveillance de l'entrée, puis relancez.", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Relancer Lisière") { permissions.relaunch() }
                }
            }
            HStack(alignment: .top, spacing: 12) {
                icon(permissions.receivesTouches)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Lecture du trackpad").fontWeight(.semibold)
                    Text(trackpadText).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var trackpadText: String {
        if permissions.trackpads.isEmpty { return "Aucun trackpad détecté." }
        let names = permissions.trackpads.map(\.name).joined(separator: ", ")
        return permissions.receivesTouches ? "\(names) : positions des doigts reçues." : "\(names) : posez un doigt sur le trackpad pour vérifier."
    }

    private func icon(_ granted: Bool) -> some View {
        Image(systemName: granted ? "checkmark.circle.fill" : "circle.dashed")
            .font(.title2).foregroundStyle(granted ? .green : .secondary).frame(width: 26)
            .accessibilityLabel(granted ? "Actif" : "En attente")
    }

    private func row(title: String, badge: String, granted: Bool, kind: PermissionCenter.Kind, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            icon(granted)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(title).fontWeight(.semibold)
                    Text(badge).font(.caption).foregroundStyle(.secondary)
                }
                Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !granted { Button("Ouvrir les Réglages") { permissions.request(kind) } }
        }
    }
}

struct OnboardingView: View {
    @ObservedObject var permissions: PermissionCenter
    @ObservedObject var store: SettingsStore
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Votre trackpad devient une surface de contrôle").font(.title2.bold())
                Text("Maintenez \(store.settings.trigger.key.label), puis utilisez les bords, la barre du haut ou tracez un cercle au centre.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            PadView(state: demo, width: 300).frame(maxWidth: .infinity)
            PermissionRows(permissions: permissions)
            HStack {
                Text("Aucune frappe n'est lue ni enregistrée.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(permissions.accessibility ? "Commencer" : "Plus tard", action: onDone).keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 540)
    }

    private var demo: HUDState {
        var state = HUDState()
        state.layout = store.settings.layout
        state.buttons = store.settings.buttons
        state.sliderRoles = [.left: store.settings.leftSlider, .right: store.settings.rightSlider]
        state.sliderValues = [.left: 0.7, .right: 0.45]
        state.activeSlider = .right
        state.stroke = (0...48).map { step in
            let angle = Double(step) / 48 * 2 * .pi
            return CGPoint(x: 0.5 + 0.15 * cos(angle), y: 0.39 + 0.24 * sin(angle))
        }
        return state
    }
}
