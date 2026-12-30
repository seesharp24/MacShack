import Foundation
import GameController

// Read the same writable Xbox pad as a game, including simultaneous controls.
@main struct TestFloatingPad {
    static func main() {
        ShackTouchPadSetConnected(true)
        defer { ShackTouchPadSetConnected(false) }
        let controller = GCController.controllers().first { String(describing: type(of: $0)) == "ShackTouchPadController" }!
        let game = controller.extendedGamepad!
        let buttons = [game.buttonA, game.buttonB, game.buttonX, game.buttonY]
        func checkFace(_ expected: GCControllerButtonInput?) {
            for button in buttons { precondition(button.isPressed == (button === expected)) }
        }
        func checkAxes(_ axes: GCControllerDirectionPad, _ x: Float, _ y: Float) {
            precondition(abs(axes.xAxis.value - x) < 0.0001 && abs(axes.yAxis.value - y) < 0.0001)
        }
        func checkNeutral() {
            checkFace(nil)
            for axes in [game.dpad, game.leftThumbstick, game.rightThumbstick] { checkAxes(axes, 0, 0) }
        }
        var pad = FloatingPad<Int>()
        let bounds = CGRect(x: 0, y: 0, width: 1024, height: 768)
        let starts = [CGPoint(x: 510, y: 385), CGPoint(x: 768, y: 512),
                      CGPoint(x: 512, y: 250), CGPoint(x: 150, y: 150)]
        func begin(_ id: Int) { pad.begin(id, at: starts[id], in: bounds) }
        func move(_ id: Int, _ x: CGFloat, _ y: CGFloat) {
            pad.move(id, to: CGPoint(x: starts[id].x + x, y: starts[id].y + y))
        }
        precondition(FloatingControl(at: .zero, in: bounds) == .dpad)
        precondition(FloatingControl(at: CGPoint(x: 512, y: 384), in: bounds) == .face)
        precondition(FloatingControl(at: CGPoint(x: 0, y: 767), in: bounds) == .leftStick)
        precondition(FloatingControl(at: CGPoint(x: 1023, y: 0), in: bounds) == .rightStick)

        // Only the D-pad and face wheel keep a neutral area.
        for id in starts.indices { begin(id) }
        checkNeutral()
        for id in [1, 3] {
            move(id, 10, 10)
            checkNeutral()
            move(id, MenuTap<Int>.tapRadius, 0)
            checkNeutral()
        }
        // Even a sub-point drag from center moves either stick. Test both
        // together, including the old dead zone boundary and full travel.
        let radius = FloatingControl.radius
        for distance: CGFloat in [0.25, 1, 6, 18, 19, radius / 2, radius, radius * 2, 0] {
            move(0, distance, 0)
            move(2, 0, distance)
            let expected = Float(min(1, distance / radius))
            checkAxes(game.leftThumbstick, expected, 0)
            checkAxes(game.rightThumbstick, 0, -expected)
            checkFace(nil)
            checkAxes(game.dpad, 0, 0)
        }
        move(0, -1, 2)
        move(2, 3, -4)
        checkAxes(game.leftThumbstick, -1 / Float(radius), -2 / Float(radius))
        checkAxes(game.rightThumbstick, 3 / Float(radius), 4 / Float(radius))
        // Menu capture clears the axes. A rejected tap keeps the same anchor.
        pad.recenter()
        checkNeutral()
        move(0, 1, 0)
        checkAxes(game.leftThumbstick, 1 / Float(radius), 0)
        precondition(pad.holds.count == 4 && ShackTouchPadTouching())
        pad.cancelAll()
        precondition(pad.holds.isEmpty && !ShackTouchPadTouching())
        checkNeutral()

        begin(0)
        let halfway = FloatingControl.radius / 2
        move(0, halfway, 0)   // crosses into the face quadrant
        begin(1)
        move(1, 1, 40)
        checkAxes(game.leftThumbstick, 0.5, 0)
        checkFace(game.buttonA)
        pad.begin(42, at: starts[1], in: bounds)
        pad.move(42, to: .zero)
        pad.end(42)
        checkFace(game.buttonA)
        begin(2)
        move(2, 0, -100)
        begin(3)
        move(3, 35, -35)
        precondition(game.dpad.right.isPressed && game.dpad.up.isPressed)
        checkAxes(game.rightThumbstick, 0, 1)
        checkAxes(game.leftThumbstick, 0.5, 0)
        checkFace(game.buttonA)
        move(0, 300, -400)
        checkAxes(game.leftThumbstick, 0.6, 0.8)
        for (x, y, button) in [(40, 15, game.buttonB), (-2, -30, game.buttonY),
                               (-30, 2, game.buttonX), (20, 20, game.buttonA)] {
            move(1, CGFloat(x), CGFloat(y))
            checkFace(button)
        }
        move(1, 1, 1)
        checkFace(nil)
        move(1, 0, 30)
        pad.end(1)
        checkFace(nil)
        checkAxes(game.leftThumbstick, 0.6, 0.8)
        checkAxes(game.rightThumbstick, 0, 1)
        for x in -1...1 {
            for y in -1...1 {
                move(3, CGFloat(40 * x), CGFloat(40 * y))
                checkAxes(game.dpad, Float(x), -Float(y))
            }
        }
        move(3, -40, 5)
        checkAxes(game.dpad, -1, 0)
        move(0, 0, 0)
        checkAxes(game.leftThumbstick, 0, 0)
        pad.end(0)
        precondition(ShackTouchPadTouching() && pad.holds.count == 2)
        begin(1)
        move(1, 0, 35)
        pad.cancelAll()
        move(1, 0, 35)
        pad.end(1)
        checkNeutral()
        precondition(!ShackTouchPadTouching() && pad.holds.isEmpty)
        print("PASS: linear sticks from 0.25 points, button dead zones, menu recentering, concurrent controls, diagonals and releases.")
    }
}
