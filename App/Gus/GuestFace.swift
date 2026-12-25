import SwiftUI

/// The guests from Assets/Guests, drawn so they can blink. A different one turns up for each visit.
struct GuestFace: View {
    let index: Int
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) var calm
    private let here = State(initialValue: false)

    static let count = art.count

    var body: some View {
        let art = Self.art[index % Self.count]
        ZStack {
            art.body.scale(size / 100, anchor: .topLeading).fill(art.color)
            art.eyes.scale(size / 100, anchor: .topLeading).fill(Color.gusEyes)
                .phaseAnimator(calm ? [1.0] : [1.0, 0.1, 1.001]) { eyes, open in
                    eyes.scaleEffect(y: open, anchor: UnitPoint(x: 0.5, y: 0.46))
                } animation: { open in
                    open < 0.5 ? .easeOut(duration: 0.07).delay(3.4) : .easeOut(duration: 0.11)
                }
        }
        .frame(width: size, height: size)
        .opacity(here.wrappedValue ? 1 : 0)
        .scaleEffect(here.wrappedValue || calm ? 1 : 0.5)
        .rotationEffect(.degrees(here.wrappedValue || calm ? 0 : -24))
        .animation(Motion.pop.delay(0.25), value: here.wrappedValue)
        .onAppear { here.wrappedValue = true }
        .accessibilityHidden(true)
    }

    private struct Art { let color: Color, body: Path, eyes: Path }

    private static func path(circles: [(Double, Double, Double)] = [], _ outlines: [[Double]]) -> Path {
        var p = Path()
        for (x, y, r) in circles { p.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
        for o in outlines {
            func point(_ i: Int) -> CGPoint { CGPoint(x: o[i], y: o[i + 1]) }
            p.move(to: point(0))
            for i in stride(from: 2, to: o.count, by: 6) { p.addCurve(to: point(i + 4), control1: point(i), control2: point(i + 2)) }
            p.closeSubpath()
        }
        return p
    }

    private static let art: [Art] = [
        Art(color: .gusPink,
            body: path([[87.79, 48.63, 87.79, 70.54, 73.1, 85.09, 50.98, 85.09, 28.85, 85.09, 14.16, 70.54, 14.16, 48.63, 14.16, 26.72, 28.85, 12.17, 50.98, 12.17, 73.1, 12.17, 87.79, 26.72, 87.79, 48.63]]),
            eyes: path([[43.24, 44.62, 43.75, 53.39, 43.75, 53.39, 40.05, 53.61, 36.35, 53.82, 36.35, 53.82, 35.83, 45.05, 35.32, 36.28, 35.32, 36.28, 39.03, 36.06, 42.73, 35.85, 42.73, 35.85, 43.24, 44.62],
                        [65.12, 45.6, 65.09, 55.9, 65.09, 55.9, 60.93, 55.89, 56.78, 55.88, 56.78, 55.88, 56.81, 45.58, 56.83, 35.29, 56.83, 35.29, 60.99, 35.3, 65.14, 35.31, 65.14, 35.31, 65.12, 45.6]])),
        Art(color: .gusCream,
            body: path([[77.55, 44.42, 84.55, 72.3, 84.55, 72.3, 57.61, 79.05, 30.68, 85.81, 30.68, 85.81, 23.69, 57.93, 16.69, 30.05, 16.69, 30.05, 43.62, 23.29, 70.56, 16.53, 70.56, 16.53, 77.55, 44.42]]),
            eyes: path([[41.23, 53.7, 39.7, 61, 39.7, 61, 37.01, 60.43, 34.33, 59.87, 34.33, 59.87, 35.86, 52.57, 37.39, 45.27, 37.39, 45.27, 40.08, 45.83, 42.77, 46.39, 42.77, 46.39, 41.23, 53.7],
                        [62.11, 53.93, 60.47, 62.18, 60.47, 62.18, 57.21, 61.53, 53.95, 60.89, 53.95, 60.89, 55.59, 52.64, 57.22, 44.38, 57.22, 44.38, 60.49, 45.03, 63.75, 45.68, 63.75, 45.68, 62.11, 53.93]])),
        Art(color: .gusPink,
            body: path(circles: [(32.31, 44.64, 14.87), (43.49, 37.65, 15.8), (59.29, 37.65, 14.22), (70.46, 44.64, 11.83)], [[76.99, 49.57, 76.39, 55.31, 71.74, 61, 67.47, 65.06, 63.2, 69.12, 56.86, 73.8, 51.39, 73.91, 45.91, 74.02, 39.43, 69.77, 34.62, 65.72, 29.81, 61.66, 23.27, 55.66, 22.54, 49.57, 21.81, 43.49, 25.45, 33.27, 30.26, 29.23, 35.07, 25.2, 44.59, 25.13, 51.39, 25.37, 58.18, 25.61, 66.76, 26.63, 71.03, 30.66, 75.29, 34.7, 77.58, 43.84, 76.99, 49.57]]),
            eyes: path([[48.98, 45.92, 48.13, 50.43, 47.87, 50.78, 45.62, 50.36, 43.37, 49.93, 43.25, 49.51, 44.09, 45, 44.94, 40.49, 45.2, 40.15, 47.45, 40.57, 49.7, 40.99, 49.82, 41.41, 48.98, 45.92],
                        [61.84, 45.77, 61.22, 49.83, 61.01, 50.15, 59.19, 49.87, 57.37, 49.59, 57.26, 49.22, 57.88, 45.17, 58.5, 41.12, 58.71, 40.79, 60.53, 41.07, 62.35, 41.35, 62.46, 41.72, 61.84, 45.77]])),
        Art(color: .gusCream,
            body: path(circles: [(70.24, 30.58, 5.75), (77.46, 56.76, 5.75), (58.4, 76.1, 5.75), (32.12, 69.26, 5.75), (24.9, 43.09, 5.75), (43.96, 23.75, 5.75)], [[76.36, 49.92, 76.36, 65.07, 66.46, 74.88, 51.18, 74.88, 35.9, 74.88, 25.99, 65.07, 25.99, 49.92, 25.99, 34.78, 35.9, 24.96, 51.18, 24.96, 66.46, 24.96, 76.36, 34.78, 76.36, 49.92]]),
            eyes: path([[43.48, 49.53, 43.68, 53.55, 43.47, 54.09, 41.71, 54.17, 39.95, 54.26, 39.69, 53.74, 39.5, 49.72, 39.3, 45.7, 39.51, 45.17, 41.27, 45.08, 43.03, 44.99, 43.29, 45.51, 43.48, 49.53],
                        [58.34, 49.79, 58.33, 53.29, 58.11, 53.75, 56.52, 53.74, 54.92, 53.73, 54.71, 53.27, 54.73, 49.77, 54.75, 46.27, 54.96, 45.82, 56.56, 45.83, 58.16, 45.83, 58.36, 46.29, 58.34, 49.79]])),
    ]
}
