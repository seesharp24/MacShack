import Foundation

// One sequence for the game and the floating controls. UIKit can deliver
// each finger to a different window. Measure each finger in its own window.
struct MenuTap<ID: Hashable> {
    enum Result { case waiting, capture, reject, open }
    static var joinTime: TimeInterval { 0.100 }
    static var tapRadius: CGFloat { 18 }
    private var starts: [ID: CGPoint] = [:]
    private var beganAt: TimeInterval = 0
    private(set) var captured = false
    var empty: Bool { starts.isEmpty }

    mutating func begin(_ fingers: [ID: CGPoint], at time: TimeInterval) -> Result {
        if empty { beganAt = time }
        guard !captured, time - beganAt <= Self.joinTime else { return .reject }
        for (id, point) in fingers {
            guard starts[id] == nil else { return .reject }
            starts[id] = point
        }
        guard starts.count <= 4 else { return .reject }
        captured = starts.count == 4
        return captured ? .capture : .waiting
    }

    mutating func change(_ fingers: [ID: CGPoint], at time: TimeInterval, lifting: Bool) -> Result {
        guard time - beganAt <= (captured ? 0.6 : Self.joinTime),
              !lifting || captured else { return .reject }
        // Release ordinary drags early, allow small variations during a tap.
        let radius: CGFloat = captured ? Self.tapRadius : 6
        for (id, point) in fingers {
            guard let origin = starts[id] else { return .reject }
            let x = point.x - origin.x, y = point.y - origin.y
            guard x * x + y * y <= radius * radius else { return .reject }
            if lifting { starts.removeValue(forKey: id) }
        }
        return captured && empty ? .open : .waiting
    }
}
