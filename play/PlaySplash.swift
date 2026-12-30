import SwiftUI
import UIKit

// Both game types use the same menu gesture. Only Mac bundles supply an icon.
struct SplashView: View {
    let game: URL?
    let name: String
    var status = ""   // under the spinner; empty: "Starting <name>…"
    var reveal: (() -> Void)?
    @State private var art: UIImage?
    @State private var tip = 0

    static let floatingTip = "Choose Floating to show controls only where you touch."
    static let tips = [
        "Choose Hide Controller for a clear view of the game.",
        "To type in the game, choose Keyboard from the menu.",
        "Choose Quit from the menu so the game can save.",
        "Keep WireGuard Loopback or LocalDevVPN connected while JIT starts.",
        "Connect a controller in Settings → Bluetooth before you start.",
        "Hold a game in Local Games to set its frame cap or prepare it again.",
        floatingTip,
    ]
    private var hintsForGame: [String] {
        game == nil ? [
            Self.tips[0],
            "Use Show Controller in the menu to bring the buttons back.",
            "Your controller choice carries over to Mac games.",
            Self.floatingTip,
            "Use the game’s own menu to save and quit.",
            Self.tips[3], Self.tips[4],
        ] : Self.tips
    }

    private var header: some View {
        HStack(spacing: 14) {
            if let art {
                Image(uiImage: art).resizable().scaledToFill().frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            } else if game == nil {
                Image(systemName: "gamecontroller.fill").font(.title)
                    .frame(width: 60, height: 60)
                    .glassEffect(.regular, in: .rect(cornerRadius: 15))
                    .accessibilityHidden(true)
            }
            Text(name).font(.title.bold()).lineLimit(2).minimumScaleFactor(0.72)
        }
    }
    private var hints: some View {
        Text("Tap anywhere in the game with four fingers to open the MacShack menu.")
            .font(.subheadline).foregroundStyle(.white.opacity(0.9))
            .fixedSize(horizontal: false, vertical: true)
    }
    private var statusRow: some View {
        HStack(alignment: .top, spacing: 10) {
            ProgressView().tint(.white)
            Text(status.isEmpty ? "Starting \(name)…" : status).font(.footnote)
        }
    }
    private var tipView: some View {
        Label(hintsForGame[tip], systemImage: "lightbulb.fill")
            .font(.footnote).padding(.horizontal, 16).padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .contentTransition(.opacity)
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let art {
                Image(uiImage: art).resizable().scaledToFill().blur(radius: 40).opacity(0.55).ignoresSafeArea()
            } else if game == nil {
                LinearGradient(colors: [.indigo.opacity(0.7), .teal.opacity(0.45)],
                               startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            }
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            // Landscape only, like the overlay above the game: diagram left, game and status right, so nothing is
            // pushed off the top of a 440 pt tall screen.
            HStack(spacing: 36) {
                DeviceDiagram().frame(width: 180, height: 180).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 14) {
                    header
                    hints
                    statusRow
                    tipView
                    if let reveal { Button("Show Game", action: reveal).buttonStyle(.glass) }
                }
                    .frame(maxWidth: 420, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(24)
            .foregroundStyle(.white)
        }
        .task {
            if let game { art = await Artwork.icon(forApp: game) }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                withAnimation(.easeInOut(duration: 0.4)) { tip = (tip + 1) % hintsForGame.count }
            }
        }
    }
}

// The four fingertips land together. Core Animation keeps the illustration
// moving while the main thread loads the game. Leave the dots visible at rest.
private struct DeviceDiagram: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 180, height: 180))
        let tablet = UIDevice.current.userInterfaceIdiom == .pad
        let screen = CALayer()
        screen.bounds = CGRect(x: 0, y: 0, width: 160, height: tablet ? 120 : 78)
        screen.position = CGPoint(x: 90, y: 90)
        screen.cornerRadius = tablet ? 13 : 18
        screen.borderWidth = 3
        screen.borderColor = UIColor.white.cgColor
        screen.backgroundColor = UIColor.white.withAlphaComponent(0.05).cgColor
        view.layer.addSublayer(screen)

        let heights: [CGFloat] = [5, -6, -3, 8]
        for (index, offset) in heights.enumerated() {
            let point = CGPoint(x: 35 + 30 * CGFloat(index), y: screen.bounds.midY + offset)
            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: 15, height: 15)
            dot.cornerRadius = 7.5
            dot.backgroundColor = UIColor.white.cgColor
            dot.position = point
            screen.addSublayer(dot)

            let ring = CALayer()
            ring.bounds = CGRect(x: 0, y: 0, width: 22, height: 22)
            ring.cornerRadius = 11
            ring.borderColor = UIColor.white.cgColor
            ring.borderWidth = 1.3
            ring.opacity = 0.55
            dot.addSublayer(ring)
            ring.position = CGPoint(x: dot.bounds.midX, y: dot.bounds.midY)
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard let dots = view.layer.sublayers?.first?.sublayers else { return }
        let start = CACurrentMediaTime()
        func pulse(_ path: String, _ values: [NSNumber]) -> CAKeyframeAnimation {
            let a = CAKeyframeAnimation(keyPath: path)
            a.beginTime = start
            a.values = values
            a.keyTimes = [0, 0.18, 0.26, 0.35, 0.57, 1]
            a.duration = 2.1
            a.repeatCount = .infinity
            a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: values.count - 1)
            return a
        }
        for dot in dots {
            guard let ring = dot.sublayers?.first else { continue }
            if reduceMotion {
                dot.removeAllAnimations()
                ring.removeAllAnimations()
            } else if dot.animation(forKey: "tap") == nil {
                dot.add(pulse("transform.scale", [1, 1, 0.76, 1, 1, 1]), forKey: "tap")
                ring.add(pulse("transform.scale", [0.85, 0.85, 0.95, 1.1, 1.36, 1.36]), forKey: "ripple")
                ring.add(pulse("opacity", [0, 0, 0.95, 0.8, 0, 0]), forKey: "fade")
            }
        }
    }
}
