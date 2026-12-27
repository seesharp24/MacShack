// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
@_silgen_name("test_mode") func mode(_ n: Int32)
@_silgen_name("test_counts") func check(_ starts: Int32, _ exits: Int32, _ releases: Int32)
enum TestFailure: Error { case attachment }
var calls = 0
var notes = [String]()
for n in 1...5 {
    mode(Int32(n))
    do {
        let v = try JITLoopback.withSession(note: { notes.append($0) }) {
            calls += 1
            check(Int32(n),Int32(n-1),n == 1 ? 0 : 1)
            return 42
        }
        precondition(v == 42 && n < 4)
    } catch {
        precondition(n >= 4 && error.localizedDescription.contains("Loopback Assist"))
    }
}
check(5,5,2)
precondition(calls == 3 && notes.count == 5)
mode(1)
do {
    try JITLoopback.withSession(note: { notes.append($0) }) { throw TestFailure.attachment }
    fatalError("Failure suppressed")
} catch TestFailure.attachment { check(6,6,3) }
print("PASS: owned, borrowed and alternate routes, no reply, busy port and error cleanup.")
