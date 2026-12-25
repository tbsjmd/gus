import AppKit
import GusKit
import SwiftUI

/// What the main cover shows. VisitController decides everything; this only draws it.
@MainActor
final class VisitModel: ObservableObject {
    /// `arriving` is the first moment of a new visit, with nobody but Gus on screen.
    enum Phase { case arriving, visiting, asking, goodbye }

    @Published var phase = Phase.arriving
    /// Where Gus was in the start window. He stays there until the circle has passed him.
    @Published var from: Shot?
    let browser = GuestBrowser()
    let guest = Int.random(in: 0..<GuestFace.count)
    var onGiveBack: () -> Void = {}
    var onUnlock: () -> Void = {}
    var onNotDoneYet: () -> Void = {}
    var onLeave: () -> Void = {}
}

struct VisitScreen: View {
    @ObservedObject var model: VisitModel
    @ObservedObject var browser: GuestBrowser
    let gus: Gus
    let stage: StageView
    @Environment(\.accessibilityReduceMotion) var calm

    init(model: VisitModel, gus: Gus) {
        self.model = model
        self.gus = gus
        browser = model.browser
        stage = StageView(gus: gus, scene: Self.scene(model.phase, isHome: true, from: model.from))
    }

    static func scene(_ phase: VisitModel.Phase, isHome: Bool, from: Shot?) -> (CGSize) -> StageScene {
        { size in
            // The main cover's bottom left is where macOS measures every display from, so this needs no converting.
            if let from { return StageScene(shot: from, pose: .duty, breathes: false, refusals: []) }
            func shot(_ x: Double, _ floor: Double, _ scale: Double, yaw: Double = -0.3, spread: Double = 0,
                      _ background: SIMD3<Double> = Brand.thistle) -> Shot {
                Shot(x: x, floor: floor, scale: scale, turn: 0.04, yaw: yaw, pitch: 0.15, spread: spread, background: background)
            }
            let big = min(size.width * 0.135, size.height * 0.24), low = size.height * 0.5 - 1.25 * big
            switch phase {
            case .arriving, .visiting:
                return StageScene(shot: isHome ? shot(size.width - 150, 16, 58) : shot(size.width - 58, 6, 18),
                                  pose: .duty, breathes: false, refusals: ["Nope.", "Still nope.", "He lives here now."])
            case .asking:
                return StageScene(shot: shot(size.width * 0.75, low, big, yaw: 0.3), pose: .hold, refusals: ["Nope.", "Owner only.", "Nice try."])
            case .goodbye:
                return StageScene(shot: shot(size.width * 0.75, low, big, spread: 1, Brand.cream), pose: .welcome, refusals: [])
            }
        }
    }

    private struct Layout {
        let size: CGSize, top: CGFloat, isHome: Bool
        var headerMiddle: CGFloat { top + (isHome ? 58 : 36) }
        var footerMiddle: CGFloat { size.height - (isHome ? 52 : 26) }
        var card: CGRect {
            isHome ? CGRect(x: 36, y: top + 112, width: size.width - 72, height: size.height - top - 112 - 168) : page
        }
        /// The page is always this size, so it never has to lay itself out again while the card moves.
        var page: CGRect { CGRect(x: 12, y: top + 72, width: size.width - 24, height: size.height - top - 72 - 52) }
        var address: CGRect {
            if isHome {
                let w = min(620, card.width - 80)
                return CGRect(x: card.midX - w / 2, y: card.midY - 8, width: w, height: 64)
            }
            return CGRect(x: 128, y: headerMiddle - 24, width: size.width - 128 - 178, height: 48)
        }
    }

    var body: some View {
        GeometryReader { g in
            // The main cover is always on the first display. Its camera housing, if it has one, hides the top.
            let at = Layout(size: g.size, top: NSScreen.screens.first?.safeAreaInsets.top ?? 0, isHome: browser.isHome)
            ZStack(alignment: .topLeading) {
                Stage(view: stage, scene: Self.scene(model.phase, isHome: browser.isHome, from: model.from))
                // Each has a zIndex because SwiftUI draws a view that's leaving behind everything else, even Gus.
                switch model.phase {
                case .arriving:
                    EmptyView()
                case .visiting:
                    card(at).zIndex(1).transition(.move(edge: .bottom))
                    address(at).zIndex(2).transition(browser.isHome ? .move(edge: .bottom) : .move(edge: .top))
                    header(at).zIndex(2).transition(.move(edge: .top).combined(with: .opacity))
                    footer(at).zIndex(2).transition(.opacity)
                case .asking:
                    asking(g.size).zIndex(1).transition(.opacity.animation(.easeOut(duration: 0.18)))
                case .goodbye:
                    goodbye(g.size).zIndex(1).transition(.opacity.animation(.easeOut(duration: 0.18)))
                }
                QuipBubble(gus: gus, width: g.size.width).zIndex(3)
            }
            .animation(calm ? nil : Motion.glide, value: model.phase)
            .animation(calm ? nil : Motion.glide, value: browser.isHome)
        }
        .foregroundStyle(Color.gusMocha)
        .tint(.gusMocha)
        .ignoresSafeArea()
    }

    // MARK: The guest's browser

    private func card(_ at: Layout) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: at.isHome ? 32 : 18, style: .continuous).fill(.white)
                .frame(width: at.card.width, height: at.card.height)
                .position(x: at.card.midX, y: at.card.midY)
            if at.isHome {
                VStack(spacing: 20) {
                    Headline(lines: ["Where to?"], size: 68, delay: 0.2)
                    Text("Search or type an address").font(Brand.font(17)).arrives(0.3)
                }
                .frame(width: at.card.width, height: 160, alignment: .bottom)
                .position(x: at.card.midX, y: at.address.minY - 24 - 80)
                .transition(.opacity.animation(.easeOut(duration: 0.12)))
                Text(browser.note ?? "Your history and sign-ins disappear when you’re done.")
                    .font(Brand.font(17))
                    .contentTransition(.opacity)
                    .arrives(0.38)
                    .position(x: at.card.midX, y: at.address.maxY + 36)
                    .transition(.opacity.animation(.easeOut(duration: 0.12)))
            }
            Hosted(view: browser.page)
                .frame(width: at.page.width, height: at.page.height)
                .position(x: at.page.midX, y: at.page.midY)
                .opacity(at.isHome ? 0 : 1)
                .allowsHitTesting(!at.isHome)
                .animation(at.isHome ? nil : .easeOut(duration: 0.25).delay(calm ? 0 : 0.4), value: at.isHome)
        }
    }

    private func address(_ at: Layout) -> some View {
        HStack(spacing: 12) {
            Hosted(view: browser.address).fixedSize(horizontal: false, vertical: true).offset(y: 3)
            Button("Go", systemImage: "arrow.right") { browser.go() }
                .labelStyle(.iconOnly)
                .buttonStyle(RoundButton(size: at.isHome ? 44 : 34))
        }
        .padding(.leading, 24)
        .padding(.trailing, at.isHome ? 10 : 7)
        .frame(width: at.address.width, height: at.address.height)
        .background(alignment: .leading) {
            Color.gusPink.opacity(browser.isLoading ? 0.55 : 0)
                .scaleEffect(x: browser.progress, anchor: .leading)
                .animation(.easeOut(duration: 0.3), value: browser.progress)
                .animation(.easeOut(duration: 0.4), value: browser.isLoading)
        }
        .background(.white)
        .clipShape(.capsule)
        .overlay { Capsule().strokeBorder(Color.gusMocha, lineWidth: at.isHome ? 3 : 2) }
        .position(x: at.address.midX, y: at.address.midY)
    }

    private func header(_ at: Layout) -> some View {
        ZStack {
            if at.isHome {
                HStack(spacing: 20) {
                    GuestFace(index: model.guest, size: 60)
                    Text("Hi! Make yourself at home.").font(Brand.font(26, .bold)).tracking(-0.4).arrives(0.3)
                }
                .padding(.leading, 40)
                .frame(width: at.size.width, alignment: .leading)
                .transition(.move(edge: .leading).combined(with: .opacity))
            } else {
                HStack(spacing: 8) {
                    Button("Back", systemImage: "chevron.left") { browser.back() }.disabled(!browser.canGoBack)
                    Button(browser.isLoading ? "Stop" : "Reload", systemImage: browser.isLoading ? "xmark" : "arrow.clockwise") { browser.reloadOrStop() }
                        .contentTransition(.symbolEffect(.replace))
                }
                .labelStyle(.iconOnly)
                .buttonStyle(RoundButton(size: 46))
                .padding(.leading, 16)
                .frame(width: at.size.width, alignment: .leading)
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
            Button("Give it back", action: model.onGiveBack)
                .buttonStyle(PillButton(height: 48))
                .padding(.trailing, at.isHome ? 36 : 16)
                .frame(width: at.size.width, alignment: .trailing)
        }
        .frame(height: 64)
        .position(x: at.size.width / 2, y: at.headerMiddle)
    }

    private func footer(_ at: Layout) -> some View {
        Text(at.isHome ? "Gus is sitting on everything else." : browser.note ?? "Gus is sitting on everything else.")
            .font(Brand.font(16, .semibold))
            .contentTransition(.opacity)
            .animation(.easeOut(duration: 0.2), value: browser.note)
            .padding(.leading, at.isHome ? 40 : 24)
            .frame(width: at.size.width, alignment: .leading)
            .position(x: at.size.width / 2, y: at.footerMiddle)
    }

    // MARK: The owner's part

    private func words(_ size: CGSize, _ lines: [String], _ text: String, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Headline(lines: lines, size: min(size.width * 0.068, 112), delay: 0.12).thud(gus, 0)
            Text(text)
                .font(Brand.font(21))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: min(size.width * 0.36, 460), alignment: .leading)
                .padding(.top, 32)
                .arrives(0.22).thud(gus, 1)
            HStack(spacing: 12, content: buttons).padding(.top, 32).arrives(0.3).thud(gus, 2)
        }
        .padding(.leading, size.width * 0.08)
        .frame(width: size.width, height: size.height, alignment: .leading)
    }

    private func asking(_ size: CGSize) -> some View {
        words(size, ["Is that", "you?"], "Gus only moves for the owner. Use Touch ID or your Mac password.") {
            Button("Use Touch ID or password", action: model.onUnlock).buttonStyle(PillButton()).keyboardShortcut(.defaultAction)
            Button("Not done yet", action: model.onNotDoneYet).buttonStyle(PillButton(kind: .quiet))
        }
    }

    private func goodbye(_ size: CGSize) -> some View {
        words(size, ["All yours", "again."], "The visit’s history, cookies and sign-ins are gone. Your windows are where you left them.") {
            Button("Back to my Mac", action: model.onLeave).buttonStyle(PillButton()).keyboardShortcut(.defaultAction)
        }
    }
}
