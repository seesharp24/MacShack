import Foundation

// The screen decides ownership only at touch-down. All vectors below are in
// controller coordinates (up is positive), relative to that finger's origin.
enum FloatingControl: CaseIterable {
    case dpad, rightStick, leftStick, face

    static let radius: CGFloat = 68
    static let buttonDeadZone = MenuTap<ObjectIdentifier>.tapRadius

    init(at point: CGPoint, in bounds: CGRect) {
        let left = point.x < bounds.midX
        if point.y < bounds.midY { self = left ? .dpad : .rightStick }
        else { self = left ? .leftStick : .face }
    }

    func value(from origin: CGPoint, to point: CGPoint) -> CGPoint {
        let x = point.x - origin.x, y = origin.y - point.y
        let length = hypot(x, y)
        switch self {
        case .leftStick, .rightStick:
            // Track the finger one-to-one and clamp only at the outer ring.
            let scale = max(Self.radius, length)
            return CGPoint(x: x / scale, y: y / scale)
        case .dpad:
            guard length > Self.buttonDeadZone else { return .zero }
            // Eight sectors. Both axes are held in a diagonal sector.
            let threshold = length * sin(CGFloat.pi / 8)
            func axis(_ v: CGFloat) -> CGFloat { abs(v) > threshold ? (v > 0 ? 1 : -1) : 0 }
            return CGPoint(x: axis(x), y: axis(y))
        case .face:
            guard length > Self.buttonDeadZone else { return .zero }
            if abs(x) > abs(y) { return CGPoint(x: x > 0 ? 1 : -1, y: 0) }
            return CGPoint(x: 0, y: y > 0 ? 1 : -1)
        }
    }

    private func button(_ value: CGPoint) -> ShackPadButton {
        if value.x != 0 { return value.x > 0 ? .B : .X }
        return value.y > 0 ? .Y : .A
    }

    func send(from old: CGPoint, to new: CGPoint) {
        guard old != new else { return }
        switch self {
        case .leftStick, .rightStick:
            ShackTouchPadStick(self == .leftStick ? 0 : 1, Float(new.x), Float(new.y))
        case .dpad:
            ShackTouchPadDpad(Float(new.x), Float(new.y))
        case .face:
            if old != .zero { ShackTouchPadButton(button(old), false) }
            if new != .zero { ShackTouchPadButton(button(new), true) }
        }
    }
}

// One owner per quadrant. A second finger there cannot steal the control or
// release it when lifted. Send only the changes to the shared virtual pad.
struct FloatingPad<ID: Hashable> {
    struct Hold {
        let id: ID
        let origin: CGPoint
        var value = CGPoint.zero
    }
    private(set) var holds: [FloatingControl: Hold] = [:]

    private func control(for id: ID) -> FloatingControl? {
        holds.first { $0.value.id == id }?.key
    }

    mutating func begin(_ id: ID, at point: CGPoint, in bounds: CGRect) {
        let control = FloatingControl(at: point, in: bounds)
        guard holds[control] == nil, self.control(for: id) == nil else { return }
        holds[control] = Hold(id: id, origin: point)
        ShackTouchPadSetTouching(true)
    }

    mutating func move(_ id: ID, to point: CGPoint) {
        guard let control = control(for: id), let hold = holds[control] else { return }
        let value = control.value(from: hold.origin, to: point)
        guard hold.value != value else { return }
        holds[control]?.value = value
        control.send(from: hold.value, to: value)
    }

    mutating func end(_ id: ID) {
        guard let control = control(for: id), let hold = holds.removeValue(forKey: control) else { return }
        control.send(from: hold.value, to: .zero)
        if holds.isEmpty { ShackTouchPadSetTouching(false) }
    }

    mutating func cancelAll() {
        for hold in holds.values { end(hold.id) }
    }

    // Four fingers may be opening the menu. Keep the original anchors in
    // case movement turns the tap into a drag.
    mutating func recenter() {
        for hold in holds.values where hold.value != .zero { move(hold.id, to: hold.origin) }
    }
}
