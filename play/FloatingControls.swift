import UIKit

// The window routes the entire touch surface here, even before any ring is visible.
final class FloatingControlsView: UIView {
    weak var menuListener: UIGestureRecognizer?
    private var menuCaptured: Bool { menuListener?.state == .began || menuListener?.state == .changed }
    private var pad = FloatingPad<ObjectIdentifier>()
    private var rings: [FloatingControl: Ring] = [:]
    private var lastBounds = CGRect.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        for control in FloatingControl.allCases {
            let ring = Ring(control)
            rings[control] = ring
            addSubview(ring)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(cancel),
            name: UIApplication.willResignActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if let event {
            guard event.type == .touches else { return false }
            if let touches = event.allTouches, !touches.isEmpty,
               !touches.contains(where: { $0.type == .direct }) { return false }
        }
        return bounds.contains(point)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if pad.holds.isEmpty { lastBounds = bounds }
        for touch in touches where touch.type == .direct {
            pad.begin(ObjectIdentifier(touch), at: touch.location(in: self), in: bounds)
        }
        if menuCaptured { pad.recenter() }
        refresh()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !menuCaptured else { return }
        for touch in touches { pad.move(ObjectIdentifier(touch), to: touch.location(in: self)) }
        refresh()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { pad.end(ObjectIdentifier(touch)) }
        refresh()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }
    override func willMove(toWindow window: UIWindow?) {
        if window == nil { cancel() }
        super.willMove(toWindow: window)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds != lastBounds { cancel(); lastBounds = bounds }
    }
    @objc private func cancel() {
        pad.cancelAll()
        refresh()
    }
    private func refresh() {
        for (control, ring) in rings {
            guard let hold = pad.holds[control] else {
                if !ring.isHidden { ring.isHidden = true }
                continue
            }
            if ring.isHidden {
                ring.center = hold.origin
                ring.isHidden = false
            }
            ring.value = hold.value
        }
    }
}

// Only the small wheel whose selection changed needs redrawing. Sticks just
// move a separate thumb over a static ring, even on high refresh rate screens.
private final class Ring: UIView {
    private let control: FloatingControl
    private let radius = FloatingControl.radius
    private let thumb: UIView?
    private var middle: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    var value = CGPoint.zero {
        didSet {
            guard value != oldValue else { return }
            guard let thumb else { setNeedsDisplay(); return }
            thumb.center = CGPoint(x: middle.x + value.x * radius, y: middle.y - value.y * radius)
        }
    }

    init(_ control: FloatingControl) {
        self.control = control
        thumb = control == .leftStick || control == .rightStick ? UIView() : nil
        let size = 2 * (FloatingControl.radius + 1)
        super.init(frame: CGRect(x: 0, y: 0, width: size, height: size))
        isUserInteractionEnabled = false
        isHidden = true
        isOpaque = false
        backgroundColor = .clear
        if let thumb {
            thumb.bounds.size = CGSize(width: 42, height: 42)
            thumb.center = middle
            thumb.backgroundColor = UIColor.white.withAlphaComponent(0.65)
            thumb.layer.cornerRadius = 21
            thumb.layer.borderWidth = 1.5
            thumb.layer.borderColor = UIColor.white.cgColor
            thumb.layer.shadowOpacity = 0.4
            thumb.layer.shadowOffset = CGSize(width: 0, height: 1)
            thumb.layer.shadowPath = UIBezierPath(ovalIn: thumb.bounds).cgPath
            addSubview(thumb)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ rect: CGRect) {
        let circle = UIBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1))
        UIColor.black.withAlphaComponent(0.48).setFill()
        circle.fill()
        if thumb == nil { drawSectors() }
        UIColor.white.withAlphaComponent(0.72).setStroke()
        circle.lineWidth = 1.5
        circle.stroke()
        guard thumb == nil else { return }
        let inset = middle.x - FloatingControl.buttonDeadZone
        let neutral = UIBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
        UIColor.black.withAlphaComponent(0.3).setFill()
        neutral.fill()
        neutral.stroke()
    }

    private func drawSectors() {
        // Clockwise from the right, with boundaries halfway between the labels.
        let labels = control == .face ? ["B", "A", "X", "Y"] : ["→", "↓", "←", "↑"]
        let colors: [UIColor] = [.systemRed, .systemGreen, .systemBlue, .systemYellow]
        let active = [value.x > 0, value.y < 0, value.x < 0, value.y > 0]
        let font = UIFont.systemFont(ofSize: control == .face ? 23 : 26, weight: .heavy)
        for i in labels.indices {
            let angle = CGFloat(i) * .pi / 2
            let wedge = UIBezierPath()
            wedge.addArc(withCenter: middle, radius: radius, startAngle: angle - .pi / 4,
                         endAngle: angle + .pi / 4, clockwise: true)
            wedge.addArc(withCenter: middle, radius: FloatingControl.buttonDeadZone, startAngle: angle + .pi / 4,
                         endAngle: angle - .pi / 4, clockwise: false)
            wedge.close()
            let tint: UIColor = control == .face ? colors[i] : .white
            if active[i] {
                tint.withAlphaComponent(0.92).setFill()
                wedge.fill()
            }
            UIColor.white.withAlphaComponent(0.34).setStroke()
            wedge.stroke()
            let label = labels[i] as NSString
            let ink: UIColor = active[i] ? .black : tint
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            let size = label.size(withAttributes: attributes)
            let position = CGPoint(x: middle.x + cos(angle) * 0.65 * radius - size.width / 2,
                                   y: middle.y + sin(angle) * 0.65 * radius - size.height / 2)
            label.draw(at: position, withAttributes: attributes)
        }
    }
}
