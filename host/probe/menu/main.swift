import Foundation

typealias Tap = MenuTap<Int>
func points(_ ids: [Int], shift: CGFloat = 0) -> [Int: CGPoint] {
    Dictionary(uniqueKeysWithValues: ids.map { ($0, CGPoint(x: CGFloat($0)*87 + shift, y: CGFloat($0)*22)) })
}
let four = [1, 2, 3, 4]
var success = 0
// All splits between the upper controller and the lower game. Lift in
// either order. UIKit may batch several fingers in the same callback.
for bits in 0..<16 {
    let first = four.filter { bits & (1 << ($0-1)) != 0 }
    let second = four.filter { !first.contains($0) }
    let groups = [first,second].filter { !$0.isEmpty }
    for reverse in [false,true] {
        var seq = Tap()
        for (i, ids) in groups.enumerated() {
            precondition(seq.begin(points(ids), at: 1 + Double(i)*0.04) == (i+1 == groups.count ? .capture : .waiting))
        }
        precondition(seq.captured)
        precondition(seq.change(points(four,shift: 3), at: 1.1, lifting: false) == .waiting)
        for (i, ids) in (reverse ? Array(groups.reversed()) : groups).enumerated() {
            precondition(seq.change(points(ids), at: 1.18 + Double(i)*0.06, lifting: true) == (i+1 == groups.count ? .open : .waiting))
        }
        precondition(seq.empty)
        success += 1
    }
}
var seq = Tap()
for i in four {
    precondition(seq.begin(points([i]), at: Double(i)*0.02) == (i == 4 ? .capture : .waiting))
}
for i in four.reversed() {
    precondition(seq.change(points([i]), at: 0.22 - Double(i)*0.02, lifting: true) == (i == 1 ? .open : .waiting))
}
success += 1
var rejected = 0
func reject(_ result: Tap.Result) { precondition(result == .reject); rejected += 1 }
for count in 1...3 {
    seq = Tap()
    let fingers = points(Array(four.prefix(count)))
    precondition(seq.begin(fingers, at: 0) == .waiting)
    reject(seq.change(fingers, at: 0.08, lifting: true))
}
seq = Tap()
reject(seq.begin(points([1,2,3,4,5]), at: 0))
seq = Tap()
_ = seq.begin(points([1]), at: 0)
reject(seq.begin(points([2,3,4]), at: 0.16))
seq = Tap()
_ = seq.begin(points([1]), at: 0)
reject(seq.change(points([1],shift: 10), at: 0.025, lifting: false))
var held = Tap()
precondition(held.begin(points(four), at: 0) == .capture)
seq = held
reject(seq.change(points([3],shift: 40), at: 0.18, lifting: false))
seq = held
reject(seq.change(points(four), at: 0.61, lifting: true))
seq = held
reject(seq.begin(points([5]), at: 0.01))
seq = held
_ = seq.change(points([3]), at: 0.11, lifting: true)
reject(seq.begin(points([5]), at: 0.12))
print("PASS: \(success) four-finger taps, \(rejected) rejected partial, slow, extra-finger and movement cases.")

@MainActor func checkOverlay() {
    let suite = "play.overlay.tests." + UUID().uuidString
    let settings = UserDefaults(suiteName: suite)!
    defer { settings.removePersistentDomain(forName: suite) }
    let windows = PlayOverlayModel(name: "Test", app: nil, defaults: settings)
    precondition(windows.controllerLayout == .classic)
    precondition(windows.windows && windows.loading && !windows.menuAvailable)
    precondition(windows.controllerConnected && !windows.controllerShown)
    windows.reveal()
    precondition(windows.loading && !windows.canReveal)
    windows.message = "Preparing"
    windows.windowsStarted()
    precondition(windows.loading && windows.canReveal && windows.message == nil)
    windows.firstFrame()
    precondition(windows.menuAvailable && windows.controllerShown)
    var events: [Bool] = []
    windows.panelChanged = { events.append($0) }
    windows.showPanel = true
    precondition(!windows.menuAvailable && !windows.controllerShown && windows.controllerConnected)
    windows.changeControllerPreference()
    precondition(events == [true, false] && !windows.controllerConnected && windows.menuAvailable)
    windows.physicalPad = true
    windows.physicalPad = false
    precondition(!windows.controllerShown)

    let mac = PlayOverlayModel(name: "Test", app: URL(fileURLWithPath: "/Test.app"), defaults: settings)
    mac.windowsStarted()
    mac.reveal()
    precondition(!mac.windows && !mac.canReveal && mac.loading && !mac.controllerWanted)
    mac.loading = false
    mac.showPanel = true
    mac.changeControllerPreference()
    precondition(mac.menuAvailable && mac.controllerShown)

    let again = PlayOverlayModel(name: "Next", app: nil, defaults: settings)
    again.windowsStarted()
    again.reveal()
    precondition(again.menuAvailable && again.controllerShown)
    again.physicalPad = true
    precondition(!again.controllerConnected && !again.controllerShown && again.controllerWanted)
    again.physicalPad = false
    precondition(again.controllerShown)
    again.showPanel = true
    again.firstFrame()
    precondition(again.showPanel && !again.controllerShown)
    again.changeControllerPreference()
    again.showPanel = true
    again.chooseController(.floating)
    precondition(again.controllerShown && again.controllerLayout == .floating && !again.showPanel)
    again.changeControllerPreference()
    let next = PlayOverlayModel(name: "Next", app: mac.app, defaults: settings)
    precondition(next.controllerLayout == .floating && !next.controllerWanted)
    next.loading = false
    next.changeControllerPreference()
    precondition(next.controllerShown && next.controllerLayout == .floating)
    next.physicalPad = true
    precondition(!next.controllerShown && !next.controllerConnected)
    next.physicalPad = false
    precondition(next.controllerShown && next.controllerLayout == .floating)
    next.showPanel = true
    precondition(!next.controllerShown)
    next.chooseController(.classic)
    precondition(next.controllerShown && next.controllerLayout == .classic)
    let early = PlayOverlayModel(name: "Fast", app: nil, defaults: settings)
    precondition(early.controllerLayout == .classic)
    early.firstFrame()
    early.windowsStarted()
    precondition(early.menuAvailable && !early.loading && !early.canReveal)
    print("PASS: Windows first frame, manual reveal, shared Mac/Windows preference, panel and physical controller.")
}
MainActor.assumeIsolated { checkOverlay() }
