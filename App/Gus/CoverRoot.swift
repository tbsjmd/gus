import AppKit
import SwiftUI

/// What fills a cover window. It opens as a circle growing out of Gus, and closes back into him.
///
/// Core Animation plays both in another process, on top of where things already are: a cover that's opening is
/// already set to cover everything, and one that's closing is already set to show nothing. So if an animation is
/// cut short, or Gus freezes halfway, the screen ends up fully covered or fully clear, never half and half.
final class CoverRoot: NSView {
    static let opening = 0.72, closing = 0.62

    init(_ content: NSView, frame: NSRect) {
        super.init(frame: NSRect(origin: .zero, size: frame.size))
        wantsLayer = true
        layer?.backgroundColor = NSColor(Color.gusThistle).cgColor
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// `center` can be outside this view, so the circle carries on from one display to the next.
    func open(from center: NSPoint, calm: Bool, done: @escaping @MainActor () -> Void) {
        play(center, calm: calm, from: 0, to: 1, seconds: calm ? 0.25 : Self.opening, curve: (0.55, 0, 0.12, 1)) { [weak self] in
            self?.layer?.mask = nil
            done()
        }
    }

    func close(onto center: NSPoint, calm: Bool) {
        play(center, calm: calm, from: 1, to: 0, seconds: calm ? 0.25 : Self.closing, curve: (0.6, 0, 0.2, 1)) {}
    }

    private func play(_ center: NSPoint, calm: Bool, from: Double, to: Double, seconds: Double,
                      curve: (Float, Float, Float, Float), done: @escaping @MainActor () -> Void) {
        guard let layer else { return done() }
        let corners = [NSPoint(x: 0, y: 0), NSPoint(x: bounds.maxX, y: 0), NSPoint(x: 0, y: bounds.maxY), NSPoint(x: bounds.maxX, y: bounds.maxY)]
        let reach = corners.map { hypot($0.x - center.x, $0.y - center.y) }.max()! + 40

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { MainActor.assumeIsolated(done) }
        let motion: CABasicAnimation
        let moving: CALayer
        if calm {
            moving = layer
            motion = CABasicAnimation(keyPath: "opacity")
            layer.opacity = Float(to)
        } else {
            let circle = CALayer()
            circle.bounds = CGRect(x: 0, y: 0, width: reach * 2, height: reach * 2)
            circle.cornerRadius = reach
            circle.position = center
            circle.backgroundColor = .black
            circle.setValue(max(to, 0.0001), forKeyPath: "transform.scale")
            layer.mask = circle
            moving = circle
            motion = CABasicAnimation(keyPath: "transform.scale")
        }
        motion.fromValue = max(from, 0.0001)
        motion.toValue = max(to, 0.0001)
        motion.duration = seconds
        motion.fillMode = .backwards  // or its last frame can show for a moment before its first
        motion.timingFunction = CAMediaTimingFunction(controlPoints: curve.0, curve.1, curve.2, curve.3)
        moving.add(motion, forKey: "cover")
        CATransaction.commit()
    }
}
