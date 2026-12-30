import Foundation
import Observation

enum PlayControllerLayout: String, CaseIterable {
    case classic = "Classic"
    case floating = "Floating"
}

// A Play process hosts one game. Mac and Windows games share the player's
// controller preference, including when switching input devices mid-game.
@Observable
@MainActor
final class PlayOverlayModel {
    let name: String
    let app: URL?  // A Mac bundle supplies the splash artwork.
    var windows: Bool { app == nil }
    private let defaults: UserDefaults
    private(set) var controllerWanted: Bool
    private(set) var controllerLayout: PlayControllerLayout
    var physicalPad = false
    var panelChanged: ((Bool) -> Void)?
    var showPanel = false {
        didSet { if oldValue != showPanel { panelChanged?(showPanel) } }
    }
    var cap = 0
    var quitting = false
    var loading = true
    let splashShownAt = Date.now
    var message: String?
    private(set) var canReveal = false
    private var fading = false

    init(name: String, app: URL?, defaults: UserDefaults = .standard) {
        self.name = name
        self.app = app
        self.defaults = defaults
        controllerWanted = !defaults.bool(forKey: "touchControlsHidden")
        controllerLayout = PlayControllerLayout(rawValue: defaults.string(forKey: "touchControllerLayout") ?? "") ?? .classic
    }

    var menuAvailable: Bool { !loading && !showPanel && !quitting }
    var controllerConnected: Bool { controllerWanted && !physicalPad }
    var controllerShown: Bool { controllerConnected && menuAvailable }

    func changeControllerPreference() {
        controllerWanted.toggle()
        defaults.set(!controllerWanted, forKey: "touchControlsHidden")
        showPanel = false
    }

    func chooseController(_ layout: PlayControllerLayout) {
        controllerLayout = layout
        defaults.set(layout.rawValue, forKey: "touchControllerLayout")
        if !controllerWanted { changeControllerPreference() }
        else { showPanel = false }
    }

    // The Windows process is running, but some games spend minutes loading
    // before their first frame. Allow revealing a prompt at any time from here.
    func windowsStarted() {
        guard windows, loading, !canReveal else { return }
        message = nil
        canReveal = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            self?.reveal()
        }
    }

    func reveal() {
        if canReveal { loading = false }
    }

    func firstFrame() {
        guard loading, !fading else { return }
        fading = true
        // Preserve the Mac splash timing. Windows has already waited for JIT.
        let wait = windows ? 0 : max(2.5, 6 - Date.now.timeIntervalSince(splashShownAt))
        if wait == 0 { loading = false; return }
        Task {
            try? await Task.sleep(for: .seconds(wait))
            loading = false
        }
    }
}
