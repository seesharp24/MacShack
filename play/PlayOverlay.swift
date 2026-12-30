import GameController
import SwiftUI
import UIKit

// PlayMenuGesture opens the panel with a four-finger tap across the game and controller windows.
extension PlayOverlayModel {
    func openPanel() {
        if !windows { cap = Int(PlayFrameCap()) }
        showPanel = true
    }
    // As MacShack's panel; 120 Hz: 60, 40, 30, uncapped.
    var capChoices: [Int] { let hz = UIScreen.main.maximumFramesPerSecond; return [hz / 2, hz / 3, hz / 4, 0] }
    func setCap(_ fps: Int) { cap = fps; PlaySetFrameCap(Int32(fps)) }
    func quit() { quitting = true; PlayRequestGameQuit() }
    func toggleController() {
        changeControllerPreference()
        updatePads()
    }
    func updatePads() {
        physicalPad = GCController.controllers().contains { $0.extendedGamepad != nil && String(describing: type(of: $0)) != "ShackTouchPadController" }
        ShackTouchPadSetConnected(controllerConnected)
    }
}

private final class PlayPassthroughWindow: UIWindow {
    var model: PlayOverlayModel?
    private lazy var classic = TouchControlsView()
    private lazy var floating = FloatingControlsView()
    private var pad: UIView?
    weak var menuListener: UIGestureRecognizer?
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let model else { return nil }
        if model.showPanel || model.loading { return super.hitTest(point, with: event) }
        if model.controllerShown, let pad, pad.point(inside: convert(point, to: pad), with: event) { return pad }
        return nil
    }
    func trackPad() {
        guard let model else { return }
        let layout = withObservationTracking {
            model.controllerShown ? model.controllerLayout : nil
        } onChange: { [weak self] in Task { @MainActor in self?.trackPad() } }

        // Detach the previous view to release its holds. Only the active layout
        // may write the shared controller, including during window resizes.
        let next: UIView?
        switch layout {
        case .classic: next = classic
        case .floating:
            floating.menuListener = menuListener
            next = floating
        case nil: next = nil
        }
        guard next !== pad else { return }
        pad?.removeFromSuperview()
        pad = next
        // Floating tracks from touch-down and pauses only while the recognizer
        // has captured a four-finger tap. A rejected tap can become a drag.
        menuListener?.delaysTouchesBegan = layout != .floating
        menuListener?.cancelsTouchesInView = layout != .floating
        if let next {
            next.frame = bounds
            next.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(next)
        }
    }
}

private final class PlayOverlayController: UIHostingController<PlayOverlayView> {
    init(model: PlayOverlayModel) {
        super.init(rootView: PlayOverlayView(model: model))
        view.backgroundColor = .clear
    }
    @MainActor required dynamic init?(coder: NSCoder) { fatalError() }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
}

struct PlayOverlayView: View {
    @Bindable var model: PlayOverlayModel
    var body: some View {
        ZStack {
            if model.showPanel {
                ZStack {
                    Color.black.opacity(0.3).ignoresSafeArea()
                        .onTapGesture { if !model.quitting { model.showPanel = false } }
                    VStack(spacing: 12) {
                        Text(model.quitting ? "Saving and quitting…" : model.name).font(.title3.bold()).lineLimit(1)
                        if model.quitting {
                            ProgressView()
                        } else {
                            HStack(spacing: 12) {
                                if !model.windows {
                                    Button { model.showPanel = false; PlayToggleKeyboard() } label: { Label("Keyboard", systemImage: "keyboard") }
                                        .buttonStyle(.glass)
                                }
                                Button { model.toggleController() } label: {
                                    Label(model.controllerWanted ? "Hide Controller" : "Show Controller", systemImage: "gamecontroller")
                                }.buttonStyle(.glass)
                                if !model.windows {
                                    Button(role: .destructive) { model.quit() } label: { Label("Quit", systemImage: "xmark.circle") }
                                        .buttonStyle(.glassProminent)
                                }
                            }
                            HStack(spacing: 12) {
                                Text("Controller layout").font(.subheadline.weight(.medium))
                                ForEach(PlayControllerLayout.allCases, id: \.self) { layout in
                                    let button = Button(layout.rawValue) {
                                        model.chooseController(layout)
                                        model.updatePads()
                                    }
                                    if model.controllerWanted && model.controllerLayout == layout {
                                        button.buttonStyle(.glassProminent).accessibilityAddTraits(.isSelected)
                                    } else {
                                        button.buttonStyle(.glass)
                                    }
                                }
                            }
                            if !model.windows {
                                HStack(spacing: 8) {   // every choice at once, as plain buttons (a menu never set one: 12-08)
                                    ForEach(model.capChoices, id: \.self) { fps in
                                        let label = fps == 0 ? "Uncapped" : "\(fps) fps"
                                        if fps == model.cap {
                                            Button(label) { model.setCap(fps) }.buttonStyle(.glassProminent)
                                        } else {
                                            Button(label) { model.setCap(fps) }.buttonStyle(.glass)
                                        }
                                    }
                                }
                            }
                            Button("Back to game") { model.showPanel = false }.buttonStyle(.glass)
                        }
                    }
                    .padding(20)
                    .glassEffect(.regular, in: .rect(cornerRadius: 28))
                }
            }
            if model.loading {
                SplashView(game: model.app, name: model.name, status: model.message ?? "",
                           reveal: model.canReveal ? { model.reveal() } : nil)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.5), value: model.loading)
    }
}

@objc final class PlayOverlay: NSObject {
    @MainActor private static var window: UIWindow?
    @MainActor private static var model: PlayOverlayModel?
    @MainActor @objc static func show(name: String, app: String) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        install(PlayOverlayModel(name: name, app: URL(fileURLWithPath: app)),
                scene: scene, gameWindow: scene.windows.first ?? scene.keyWindow)
    }

    @MainActor @objc static func showWindows(name: String, window: UIWindow) {
        guard let scene = window.windowScene else { return }
        let model = PlayOverlayModel(name: name, app: nil)
        model.message = "Preparing Windows…"
        model.panelChanged = { ShackPlayInputSetMenuOpen($0) }
        install(model, scene: scene, gameWindow: window)
    }

    @MainActor private static func install(_ model: PlayOverlayModel, scene: UIWindowScene, gameWindow: UIWindow?) {
        guard window == nil else { return }
        Self.model = model
        let w = PlayPassthroughWindow(windowScene: scene)
        w.model = model
        w.windowLevel = .normal + 1
        w.backgroundColor = .clear
        w.rootViewController = PlayOverlayController(model: model)
        w.isHidden = false   // shown, never key: the game keeps keyboard and controller focus
        w.menuListener = PlayMenuGesture.install(model: model, game: gameWindow, overlay: w)
        w.trackPad()
        window = w
        model.updatePads()
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { model.updatePads() } }
        }
        NotificationCenter.default.addObserver(forName: Notification.Name("ShackGameFirstFrame"), object: nil, queue: .main) { _ in   // ShackMetal.m
            MainActor.assumeIsolated { model.firstFrame() }
        }
    }
    @MainActor @objc static func windowsStarted() { model?.windowsStarted() }
    // The splash's status line (JIT), or why the game did not start; nil: "Starting <name>…".
    @MainActor @objc static func setMessage(_ text: String?) { model?.message = text }
    // The game's main was called: if it never draws through Metal, the splash still goes 45 s later.
    @MainActor @objc static func gameStarted() {
        Task { try? await Task.sleep(for: .seconds(45)); model?.firstFrame() }
    }
}
