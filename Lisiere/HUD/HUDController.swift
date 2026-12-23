import AppKit
import SwiftUI

/// Panneau transparent au-dessus de tout, qui ne prend jamais le focus ni les clics.
final class HUDPanel: NSPanel {
    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        animationBehavior = .none
        contentView = content
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class HUDController {
    private let model = HUDModel()
    private lazy var panel: HUDPanel = {
        let view = NSHostingView(rootView: HUDRootView(model: model))
        view.sizingOptions = []
        return HUDPanel(content: view)
    }()
    private var settings = AppSettings.HUD()
    private var clearMessage: DispatchWorkItem?
    private var hide: DispatchWorkItem?
    private var shownMessageID = 0

    func apply(_ settings: AppSettings.HUD) {
        self.settings = settings
        model.showsPad = settings.showsPad
        model.scale = settings.scale
        if !settings.enabled { panel.orderOut(nil) }
    }

    func update(_ state: HUDState) {
        guard settings.enabled else { return }
        var state = state
        if state.messageID != shownMessageID {
            shownMessageID = state.messageID
            scheduleMessageRemoval()
        } else {
            state.message = model.state.message // déjà effacé ici : la file de gestes l'ignore
        }
        let wasVisible = isContentVisible
        model.state = state
        refreshVisibility(wasVisible: wasVisible)
    }

    private var isContentVisible: Bool { model.state.message != nil || (model.state.isActive && settings.showsPad) }

    private func scheduleMessageRemoval() {
        clearMessage?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            model.state.message = nil
            refreshVisibility(wasVisible: true)
        }
        clearMessage = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func refreshVisibility(wasVisible: Bool) {
        if isContentVisible {
            hide?.cancel()
            hide = nil
            if !wasVisible || !panel.isVisible {
                place()
                panel.orderFrontRegardless()
            }
        } else if wasVisible, hide == nil {
            let work = DispatchWorkItem { [weak self] in
                self?.panel.orderOut(nil)
                self?.hide = nil
            }
            hide = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
        }
    }

    private func place() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let padHeight = settings.showsPad ? HUDStyle.padWidth / model.state.aspect + 14 + 12 : 0
        let size = NSSize(width: (HUDStyle.padWidth + 40) * settings.scale, height: (padHeight + 50) * settings.scale)
        let area = screen.visibleFrame.insetBy(dx: 24, dy: 24)
        let origin: NSPoint = switch settings.position {
        case .bottomCenter: NSPoint(x: area.midX - size.width / 2, y: area.minY)
        case .bottomRight: NSPoint(x: area.maxX - size.width, y: area.minY)
        case .topRight: NSPoint(x: area.maxX - size.width, y: area.maxY - size.height)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}
