import UIKit
import UIKit.UIGestureRecognizerSubclass

// The AppKit shim replaces the root controller as windows come to the front.
// Attach to the persistent game window and the passthrough window above it.
@MainActor
final class PlayMenuGesture: NSObject {
    private typealias Tap = MenuTap<ObjectIdentifier>
    private var tap = Tap()
    private weak var model: PlayOverlayModel?
    private weak var game: Listener?
    private weak var overlay: Listener?
    private var timeout: Task<Void, Never>?

    static func install(model: PlayOverlayModel, game: UIWindow?, overlay: UIWindow) {
        let group = PlayMenuGesture()
        group.model = model
        if let game, game !== overlay {
            let listener = Listener(group)
            game.addGestureRecognizer(listener)
            group.game = listener
        }
        let controls = Listener(group)
        overlay.addGestureRecognizer(controls)
        group.overlay = controls
        NotificationCenter.default.addObserver(group, selector: #selector(interrupted),
            name: UIApplication.willResignActiveNotification, object: nil)
    }

    private var available: Bool {
        guard let model else { return false }
        return !model.showPanel && !model.quitting && model.splashApp == nil
    }

    @objc private func interrupted() { finish(open: false) }

    private func finish(open: Bool) {
        timeout?.cancel()
        timeout = nil
        tap = Tap()
        game?.finish(open)
        overlay?.finish(open)
        guard open, available else { return }
        NSLog("[MacShack Play] four-finger menu tap")
        model?.openPanel()
    }

    private func receive(_ touches: Set<UITouch>, on source: Listener, phase: UITouch.Phase) {
        guard available else { finish(open: false); return }
        let points = Dictionary(uniqueKeysWithValues: touches.map { (ObjectIdentifier($0), $0.location(in: source.view)) })
        let time = touches.map(\.timestamp).max() ?? 0
        let result: Tap.Result
        if phase == .began {
            if tap.empty {
                timeout = Task { @MainActor [weak self] in
                    do { try await Task.sleep(nanoseconds: UInt64(Tap.joinTime * 1_000_000_000)) }
                    catch { return }
                    if self?.tap.captured == false { self?.finish(open: false) }
                }
            }
            result = tap.begin(points, at: time)
        } else {
            result = tap.change(points, at: time, lifting: phase == .ended)
        }
        switch result {
        case .capture:
            timeout?.cancel()
            timeout = nil
            game?.capture()
            overlay?.capture()
        case .reject: finish(open: false)
        case .open: finish(open: true)
        case .waiting:
            if phase == .ended && source.held == 0 { source.finish(true) }
        }
    }

    private final class Listener: UIGestureRecognizer {
        let group: PlayMenuGesture
        var held = 0
        private var participating = false

        init(_ group: PlayMenuGesture) {
            self.group = group
            super.init(target: nil, action: nil)
            allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            allowedPressTypes = []
            // A completed four-finger tap must not also click or press buttons.
            delaysTouchesBegan = true
            delaysTouchesEnded = false
            cancelsTouchesInView = true
        }

        func capture() {
            if participating && state == .possible { state = .began }
        }
        func finish(_ recognized: Bool) {
            guard participating else { return }
            participating = false
            held = 0
            if state == .possible { state = .failed }
            else if state == .began || state == .changed { state = recognized ? .ended : .cancelled }
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            participating = true
            held += touches.count
            group.receive(touches, on: self, phase: .began)
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            if participating { group.receive(touches, on: self, phase: .moved) }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            guard participating else { return }
            held -= touches.count
            group.receive(touches, on: self, phase: .ended)
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            if participating { group.interrupted() }
        }
        override func reset() {
            if participating {
                participating = false
                held = 0
                group.interrupted()
            }
            super.reset()
        }
    }
}
