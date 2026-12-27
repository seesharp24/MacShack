// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

// Run on the JIT extension's serial worker. The host and Play may be suspended
// during attach. Release ownership before completing or cancelling the request.
enum JITLoopback {
    static func withSession<T>(note: (String) -> Void, perform: () throws -> T) throws -> T {
        let session = henge_emproxy_begin()
        defer { henge_emproxy_end(session) }
        let status = String(cString: session.note)
        note("Loopback Assist: " + status)
        guard session.ready else {
            throw NSError(domain: "MacShackJIT.Loopback", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Loopback Assist: " + status + ". Check WireGuard Loopback and finish any other loopback operation."
            ])
        }
        // The checked session may own its worker, reuse an existing endpoint,
        // or pass through when the standard WireGuard route isn't in use.
        return try perform()
    }
}
