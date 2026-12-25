import SwiftUI

/// One set of springs for the whole app.
enum Motion {
    /// Big things that travel: the browser, the address field.
    static let glide = Animation.spring(response: 0.58, dampingFraction: 0.88)
    /// Small things that arrive: faces, buttons, bubbles.
    static let pop = Animation.spring(response: 0.44, dampingFraction: 0.66)
    static let press = Animation.spring(response: 0.22, dampingFraction: 0.7)
}

struct PillButton: ButtonStyle {
    enum Kind { case solid, quiet }
    var kind = Kind.solid
    var height: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        PillLabel(configuration: configuration, kind: kind, height: height)
    }
}

private struct PillLabel: View {
    let configuration: ButtonStyleConfiguration
    let kind: PillButton.Kind
    let height: CGFloat
    @Environment(\.isEnabled) var isEnabled
    // Written without "@State" because the newest SDK makes that a macro only Xcode can build.
    private let hovering = State(initialValue: false)

    var body: some View {
        let over = hovering.wrappedValue && isEnabled
        configuration.label
            .font(Brand.font((height * 0.32).rounded(), .bold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(kind == .solid ? Color.gusCream : .gusMocha)
            .padding(.horizontal, height * 0.52)
            .frame(height: height)
            .background(kind == .solid ? (over ? Color.gusEyes : .gusMocha) : .gusMocha.opacity(over ? 0.17 : 0.1), in: .capsule)
            .contentShape(.capsule)
            .opacity(isEnabled ? 1 : 0.55)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.18), value: over)
            .onHover { hovering.wrappedValue = $0 }
    }
}

struct RoundButton: ButtonStyle {
    var size: CGFloat = 46
    func makeBody(configuration: Configuration) -> some View { RoundLabel(configuration: configuration, size: size) }
}

private struct RoundLabel: View {
    let configuration: ButtonStyleConfiguration
    let size: CGFloat
    @Environment(\.isEnabled) var isEnabled
    private let hovering = State(initialValue: false)

    var body: some View {
        configuration.label
            .font(.system(size: size * 0.36, weight: .bold))
            .foregroundStyle(Color.gusMocha)
            .frame(width: size, height: size)
            .background(Color.gusMocha.opacity(hovering.wrappedValue && isEnabled ? 0.17 : 0.1), in: .circle)
            .contentShape(.circle)
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(Motion.press, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.18), value: hovering.wrappedValue)
            .onHover { hovering.wrappedValue = $0 }
    }
}

/// Big words that rise into place, one line after another.
struct Headline: View {
    let lines: [String]
    let size: CGFloat
    var delay = 0.0
    @Environment(\.accessibilityReduceMotion) var calm
    private let shown = State(initialValue: false)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                Text(line)
                    .font(Brand.font(size, .bold))
                    .tracking(-0.045 * size)
                    .fixedSize()
                    .frame(height: size * 0.98)
                    .offset(y: shown.wrappedValue || calm ? 0 : size * 1.15)
                    .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.8).delay(delay + Double(i) * 0.07), value: shown.wrappedValue)
                    // Room for the tail of the y, inside the edge the words rise from.
                    .padding(.bottom, size * 0.2)
                    .padding(.trailing, size * 0.1)
                    .clipped()
                    .padding(.bottom, -size * 0.2)
            }
        }
        .foregroundStyle(Color.gusMocha)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
        .onAppear { shown.wrappedValue = true }
    }
}

/// Fades and lifts smaller things in, a moment after the words above them.
struct Arrive: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) var calm
    private let shown = State(initialValue: false)

    init(_ delay: Double) { self.delay = delay }

    func body(content: Content) -> some View {
        content
            .opacity(shown.wrappedValue ? 1 : 0)
            .offset(y: shown.wrappedValue || calm ? 0 : 18)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.6).delay(delay), value: shown.wrappedValue)
            .onAppear { shown.wrappedValue = true }
    }
}

/// He's heavy: when he lands, the things near him jump.
struct Thud: ViewModifier {
    @ObservedObject var gus: Gus
    let order: Int

    func body(content: Content) -> some View {
        let lift = -13 / (1 + Double(order) * 0.4)
        content.keyframeAnimator(initialValue: 0.0, trigger: gus.landings) { view, y in
            view.offset(y: y)
        } keyframes: { _ in
            LinearKeyframe(0, duration: 0.001 + Double(order) * 0.024)
            CubicKeyframe(lift, duration: 0.13)
            SpringKeyframe(0, duration: 0.42, spring: .init(response: 0.3, dampingRatio: 0.55))
        }
    }
}

extension View {
    func arrives(_ delay: Double) -> some View { modifier(Arrive(delay)) }
    func thud(_ gus: Gus, _ order: Int = 0) -> some View { modifier(Thud(gus: gus, order: order)) }
}

/// An AppKit view inside SwiftUI. The same one every time, so a page keeps its place.
struct Hosted: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ view: NSView, context: Context) {}
}

/// What Gus says, in a bubble by his head.
struct QuipBubble: View {
    @ObservedObject var gus: Gus
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let quip = gus.quip {
                Text(quip.text)
                    .font(Brand.font(17, .bold))
                    .foregroundStyle(Color.gusCream)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.gusMocha, in: UnevenRoundedRectangle(topLeadingRadius: 21, bottomLeadingRadius: 5, bottomTrailingRadius: 21, topTrailingRadius: 21))
                    .fixedSize()
                    .alignmentGuide(.leading) { max(0, quip.at.x + $0.width + 16 - width) }
                    .offset(x: quip.at.x, y: max(12, quip.at.y - 20))
                    .transition(.scale(scale: 0.8, anchor: .bottomLeading).combined(with: .opacity))
                    .id(quip.text)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(Motion.pop, value: gus.quip)
        .allowsHitTesting(false)
    }
}
