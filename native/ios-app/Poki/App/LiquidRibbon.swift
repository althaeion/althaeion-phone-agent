import SwiftUI

/// Althaeion 15/12 — the desktop app's background video (three flat colours that flow: coral, amber, lime),
/// drawn live behind the start flow: bands between slowly moving curves. TimelineView + Canvas at 30 frames a
/// second at most, and one still frame when Reduce Motion is on. No video file, nothing loaded.
struct LiquidRibbon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let coral = Color(red: 1.0, green: 0.388, blue: 0.333)
    static let amber = Color(red: 1.0, green: 0.722, blue: 0.0)
    static let lime = Color(red: 0.831, green: 0.922, blue: 0.0)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let seconds: Double = reduceMotion ? 12.0 : context.date.timeIntervalSinceReferenceDate
            Canvas(rendersAsynchronously: true) { gc, size in
                LiquidRibbon.draw(in: &gc, size: size, t: seconds)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Four curves cross the screen; each fills everything under it with the next colour.
    static func draw(in gc: inout GraphicsContext, size: CGSize, t: Double) {
        let colours: [Color] = [coral, amber, lime, coral, amber]
        let w = Double(size.width)
        let h = Double(size.height)
        gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colours[0]))
        let bands = 4
        let steps = 48
        for i in 1...bands {
            let k = Double(i)
            let base = h * k / Double(bands + 1)
            var path = Path()
            path.move(to: CGPoint(x: 0.0, y: h + 2.0))
            for s in 0...steps {
                let u = Double(s) / Double(steps)
                let a = sin(u * 3.1 + t * 0.21 + k * 1.7)
                let b = sin(u * 7.3 - t * 0.17 + k * 0.6)
                let y = base + h * 0.09 * a + h * 0.05 * b
                path.addLine(to: CGPoint(x: w * u, y: y))
            }
            path.addLine(to: CGPoint(x: w, y: h + 2.0))
            path.closeSubpath()
            gc.fill(path, with: .color(colours[i]))
        }
    }
}
