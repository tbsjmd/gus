import AppKit
import GusKit
import QuartzCore
import SwiftUI

/// The one Gus. The start window and the cover both show him, and he moves from one to the other.
/// He's decoration: nothing about a visit waits for him or asks him anything.
@MainActor
final class Gus: ObservableObject {
    struct Quip: Equatable { let text: String, at: CGPoint }

    var body = GusBody(shot: Shot(x: 0, floor: 0, scale: 100, turn: 0, yaw: 0, pitch: 0, background: Brand.thistle))
    /// Goes up each time he lands, so the words nearby can jump.
    @Published private(set) var landings = 0
    @Published private(set) var quip: Quip?
    /// The view that moves him. The others keep showing their last frame.
    private(set) weak var stage: StageView?
    private var hasBeenPlaced = false
    private var quiet: Task<Void, Never>?

    /// Ready about half a second after the app opens. It stays nil if this Mac can't draw 3D, and then the words
    /// and buttons carry on without him.
    private(set) var renderer: GusRenderer?

    init() {
        Task {
            renderer = await Task.detached(priority: .userInitiated) {
                do { return try GusRenderer() } catch {
                    EscapeLog.write("Couldn't draw Gus (\(error.localizedDescription)). Everything else still works.")
                    return nil
                }
            }.value
            body.drop()
            stage?.wake()
        }
    }

    var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Hands him to another view. He glides from where he was on screen, unless `cut` puts him straight there.
    func move(to stage: StageView, cut: Bool = false) {
        guard self.stage !== stage else { return }
        self.stage = stage
        body.calm = calm
        if hasBeenPlaced, !cut { stage.aim() } else { stage.cut() }
        hasBeenPlaced = true
        stage.wake()
    }

    func hop(to seat: GusBody.Seat, height: Double = 0.8) {
        body.calm = calm
        body.hop(to: seat, height: height)
        stage?.wake()
    }

    func landed(_ speed: Double) {
        guard speed > 2 else { return }
        landings += 1
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
    }

    func refuse(_ text: String) {
        body.refuse()
        stage?.wake()
        say(text)
    }

    func say(_ text: String) {
        guard let stage else { return }
        quip = Quip(text: text, at: stage.besideHim)
        quiet?.cancel()
        quiet = Task {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { quip = nil }
        }
    }

    func hush() { quiet?.cancel(); quip = nil }
}

/// Where Gus goes in a view of this size, measured from its bottom left, and what he's up to there.
struct StageScene {
    var shot: Shot
    var pose: EyePose
    /// He breathes where people look at him. During a visit he keeps still, so an idle visit costs no power.
    var breathes = true
    /// What he says when someone tries to pull him off.
    var refusals: [String]
}

final class StageView: NSView {
    private let gus: Gus
    private var scene: (CGSize) -> StageScene
    private var surface: GusRenderer.Surface?
    private var link: CADisplayLink?
    private var last = 0.0, clock = 0.0, breath = 0.0
    private var tilt = SIMD2<Double>.zero
    private var windowOrigin: NSPoint?
    private var grabbed: NSPoint?
    private var tries = 0
    private var blinking: Task<Void, Never>?
    /// Fewer pixels if this Mac can't keep up.
    private var quality = 1.0
    private var slow = 0

    private var metal: CAMetalLayer { layer as! CAMetalLayer }

    init(gus: Gus, scene: @escaping (CGSize) -> StageScene) {
        self.gus = gus
        self.scene = scene
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func makeBackingLayer() -> CALayer {
        let m = CAMetalLayer()
        m.pixelFormat = GusRenderer.format
        m.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        m.isOpaque = true
        m.backgroundColor = NSColor(Color.gusThistle).cgColor
        return m
    }

    // MARK: Where he belongs

    /// The scene, with its place turned into points across every display.
    private var goal: StageScene {
        var s = scene(bounds.size)
        let o = origin
        s.shot = Shot(x: s.shot.x + o.x, floor: s.shot.floor + o.y, scale: s.shot.scale, turn: s.shot.turn, yaw: s.shot.yaw,
                      pitch: s.shot.pitch, spread: s.shot.spread, background: s.shot.background)
        return s
    }

    var shot: Shot { goal.shot }

    private var origin: SIMD2<Double> {
        guard let window else { return .zero }
        let p = window.convertPoint(toScreen: convert(NSPoint.zero, to: nil))
        return [p.x, p.y]
    }

    func update(_ scene: @escaping (CGSize) -> StageScene) {
        self.scene = scene
        aim()
    }

    func aim() {
        guard gus.stage === self, window != nil, bounds.width > 0 else { return }
        gus.body.calm = gus.calm
        gus.body.aim(goal.shot)
        wake()
    }

    func cut() {
        guard gus.stage === self, window != nil, bounds.width > 0 else { return }
        gus.body.cut(to: goal.shot)
        wake()
    }

    /// Just up and to the right of him, from the top left of this view.
    var besideHim: CGPoint {
        let c = gus.body.center - origin, s = gus.body.shot.scale
        return CGPoint(x: c.x + 0.46 * s, y: bounds.height - c.y - 0.98 * s)
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        cut()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        wake()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        link?.invalidate()
        link = nil
        blinking?.cancel()
        guard let window else { return }
        windowOrigin = window.frame.origin
        for name in [NSWindow.didMoveNotification, NSWindow.didBecomeKeyNotification, NSWindow.didChangeOcclusionStateNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(windowChanged), name: name, object: window)
        }
        link = displayLink(target: self, selector: #selector(tick(_:)))
        link?.add(to: .main, forMode: .common)
        cut()
        blinking = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(.random(in: 2.4...6.4)))
                guard let self, self.gus.stage === self, self.window?.occlusionState.contains(.visible) == true else { continue }
                self.gus.body.blink()
                self.wake()
            }
        }
    }

    /// Carrying the start window about makes him wobble, because he's heavy.
    @objc private func windowChanged() {
        guard let now = window?.frame.origin else { return }
        if let was = windowOrigin, gus.stage === self, was != now {
            gus.body.carry(by: [now.x - was.x, now.y - was.y])
        }
        windowOrigin = now
        wake()
    }

    // MARK: Every frame

    func wake() {
        guard let link, link.isPaused || last == 0 else { return }
        last = 0
        link.isPaused = false
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard gus.stage === self, let renderer = gus.renderer else { link.isPaused = true; return }
        let dt = last == 0 ? link.duration : link.targetTimestamp - last
        last = link.targetTimestamp
        advance(dt)
        draw(renderer, now: false)
        if gus.body.isAtRest, breath == 0, tilt == .zero, grabbed == nil {
            link.isPaused = true
            last = 0
            window?.invalidateCursorRects(for: self)
        }
    }

    func advance(_ dt: Double) {
        let goal = self.goal
        let awake = goal.breathes && window?.isKeyWindow == true && !gus.body.calm
        clock += dt
        breath += ((awake ? 1 : 0) - breath) * (1 - exp(-dt * 3))
        if !awake, breath < 0.01 { breath = 0 }

        // The whole scene leans a little towards the pointer.
        var lean = SIMD2<Double>.zero, glance = SIMD2<Double>.zero
        if awake, let window {
            let p = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
            if bounds.contains(p) {
                lean = [(p.x / bounds.width - 0.5) * 0.16, (0.5 - p.y / bounds.height) * 0.06]
                // Gus watches the owner's windows, so he follows the pointer only while it's near them.
                let d = (SIMD2(p.x, p.y) + origin - gus.body.center) / gus.body.shot.scale
                if goal.pose == .duty || goal.pose == .awake, abs(d.x) < 1.6, d.y < 0.1 { glance = [max(-1, min(1, d.x)) * 20, 10] }
            }
        }
        tilt += (lean - tilt) * (1 - exp(-dt * 4))
        if lean == .zero, abs(tilt.x) + abs(tilt.y) < 0.0004 { tilt = .zero }
        gus.body.glance = glance
        gus.body.pose = grabbed != nil ? .hold : goal.pose
        let landing = gus.body.step(dt)
        if landing > 0 { gus.landed(landing) }
    }

    /// Draws one frame. `now` puts it on screen together with everything else that changes in this moment.
    func draw(_ renderer: GusRenderer, now: Bool) {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let scale = (window?.backingScaleFactor ?? 2) * quality
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if metal.drawableSize != size {
            metal.contentsScale = scale
            metal.drawableSize = size
        }
        let w = Int(size.width), h = Int(size.height)
        if surface?.width != w || surface?.height != h { surface = GusRenderer.Surface(renderer, width: w, height: h) }
        metal.device = renderer.device
        metal.presentsWithTransaction = now
        guard let surface, let drawable = metal.nextDrawable(),
              let commands = renderer.draw(gus.body, breath: sin(clock * 1.9) * 0.009 * breath, origin: origin,
                                           size: [bounds.width, bounds.height], tilt: tilt, surface: surface, to: drawable.texture)
        else { return }
        if now {
            commands.commit()
            commands.waitUntilScheduled()
            drawable.present()
        } else {
            commands.addCompletedHandler { [weak self] c in
                let time = c.gpuEndTime - c.gpuStartTime
                Task { @MainActor in self?.took(time) }
            }
            commands.present(drawable)
            commands.commit()
        }
    }

    func drawNow() {
        if let renderer = gus.renderer { draw(renderer, now: true) }
    }

    private func took(_ seconds: Double) {
        slow = seconds > 0.013 ? slow + 1 : max(0, slow - 1)
        if slow > 20, quality > 0.5 {
            quality -= 0.25
            slow = 0
        }
    }

    // MARK: Trying to move him

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func isOnGus(_ event: NSEvent) -> Bool {
        let p = convert(event.locationInWindow, from: nil)
        return gus.stage === self && gus.body.isSettled && gus.body.contains(SIMD2(p.x, p.y) + origin)
    }

    override func resetCursorRects() {
        guard gus.stage === self, gus.body.isSettled else { return }
        let c = gus.body.center - origin, s = gus.body.shot.scale
        addCursorRect(NSRect(x: c.x - 0.8 * s, y: c.y - 0.7 * s, width: 1.6 * s, height: 1.4 * s).intersection(bounds), cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        if isOnGus(event) {
            grabbed = event.locationInWindow
            gus.body.pull(x: 0, y: 0)
            NSCursor.closedHand.push()
            wake()
        } else if window?.isMovable == true {
            window?.performDrag(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let grabbed else { return }
        gus.body.pull(x: event.locationInWindow.x - grabbed.x, y: event.locationInWindow.y - grabbed.y)
        wake()
    }

    override func mouseUp(with event: NSEvent) {
        guard grabbed != nil else { return }
        grabbed = nil
        NSCursor.pop()
        if gus.body.letGo() {
            let lines = goal.refusals
            if !lines.isEmpty { gus.say(lines[tries % lines.count]) }
            tries += 1
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
        wake()
    }
}

/// Puts a stage behind SwiftUI's words.
struct Stage: NSViewRepresentable {
    let view: StageView
    let scene: (CGSize) -> StageScene

    func makeNSView(context: Context) -> StageView { view }
    func updateNSView(_ view: StageView, context: Context) { view.update(scene) }
}
