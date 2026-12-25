import Foundation
import simd

/// The pile of windows Gus sits on, in his own units (he is 1.64 tall). The shader uses the same numbers.
public enum Pile {
    /// Thickness of each window, bottom to top.
    public static let thickness = [0.34, 0.32, 0.30]
    /// How far Gus sinks into each one.
    public static let dent = [0.03, 0.06, 0.10]
    /// How much they swell when he gets off.
    public static let puff = 0.28
    public static let gap = 0.012

    /// The height of the top of the pile. `press` is 1 while Gus sits on it and 0 when nobody does.
    public static func top(press: Double) -> Double {
        zip(thickness, dent).reduce(2 * gap) { $0 + max(0.07, $1.0 * (1 + puff * (1 - press)) - $1.1 * press) }
    }
}

/// Two eyes: each a short curve through three points, drawn with a round pen. From Assets/Mascot.
public struct Eyes: Equatable, Sendable {
    public var points: [SIMD2<Double>]
    public var pens: SIMD2<Double>
}

/// The only thing about Gus's face that ever changes.
public enum EyePose: CaseIterable, Sendable {
    case awake, duty, hold, asleep, welcome

    /// Closed eyes don't blink.
    public var blinks: Bool { self != .asleep && self != .welcome }

    public var eyes: Eyes {
        func capsule(_ x: Double, _ y: Double, _ half: Double) -> [SIMD2<Double>] {
            let d = SIMD2(half * sin(.pi / 30), -half * cos(.pi / 30))
            return [[x, y] + d, [x, y], [x, y] - d]
        }
        switch self {
        case .awake: return Eyes(points: capsule(82, 72, 10) + capsule(124, 70, 10), pens: [7, 7])
        case .duty: return Eyes(points: capsule(52, 78, 10) + capsule(92, 76, 10), pens: [7, 7])
        case .hold: return Eyes(points: capsule(80, 68, 10.5) + capsule(126, 66, 10.5), pens: [9.5, 9.5])
        case .asleep:
            return Eyes(points: [[68, 76], [80, 88], [92, 77], [114, 76], [126, 88], [138, 76]], pens: [5.5, 5.5])
        case .welcome:
            return Eyes(points: [[70, 78], [82, 60], [94, 77], [114, 76], [126, 58], [138, 75]], pens: [5.5, 5.5])
        }
    }
}

/// Where Gus is on screen and how he's lit. `x`, `floor` and `scale` are in points, measured across every display
/// from the bottom left, so he can move from one window to another without a seam.
public struct Shot: Equatable, Sendable {
    var values: SIMD16<Double> = .zero

    /// `background` is linear RGB. `spread` steps back to make room for him beside the pile.
    public init(x: Double, floor: Double, scale: Double, turn: Double, yaw: Double, pitch: Double,
                spread: Double = 0, background: SIMD3<Double>) {
        values[0] = x; values[1] = floor; values[2] = scale
        values[3] = turn; values[4] = yaw; values[5] = pitch; values[6] = spread
        values[8] = background.x; values[9] = background.y; values[10] = background.z
    }

    public var x: Double { values[0] }
    public var floor: Double { values[1] }
    public var scale: Double { values[2] }
    public var turn: Double { values[3] }
    public var yaw: Double { values[4] }
    public var pitch: Double { values[5] }
    public var spread: Double { values[6] }
    public var background: SIMD3<Double> { [values[8], values[9], values[10]] }
    /// The middle of Gus when he's sitting on the pile here.
    public var middle: SIMD2<Double> { [x, floor + (Pile.top(press: 1) + 0.825) * scale] }
}

/// Gus's weight, balance and eyes. Pure arithmetic: it opens no windows and decides nothing about a visit.
public struct GusBody: Sendable {
    public enum Seat: Sendable { case pile, floor }
    private enum Mode { case waiting, seated, crouching, airborne }

    public static let besideThePile = 2.14
    private static let gravity = 17.0

    // What the renderer draws.
    public private(set) var x = 0.0, y = 7.0, z = 0.0, roll = 0.0
    public private(set) var press = 0.0, squash = 0.0, leanX = 0.0
    public private(set) var eyes = EyePose.hold.eyes
    public private(set) var openness = 1.0
    public private(set) var shot: Shot

    /// No bounces, glides or blinks: everything goes straight to where it's going. For Reduce Motion.
    public var calm = false
    public var pose = EyePose.hold
    /// Where he looks, as an offset for his eyes.
    public var glance = SIMD2<Double>.zero

    private var mode = Mode.waiting
    private var at = Seat.pile
    /// Where he's sitting, or where he'll land.
    public private(set) var destination = Seat.pile
    private var vx = 0.0, vy = 0.0, vz = 0.0, vPress = 0.0, vSquash = 0.0, vLean = 0.0
    private var crouch = 0.0, height = 0.0
    private var next: (Seat, Double)?
    private var held: (lean: Double, squash: Double)?
    private var look = SIMD2<Double>.zero
    private var blinkTime = Double.infinity
    private var target: Shot
    private var velocity = SIMD16<Double>.zero

    public init(shot: Shot) {
        self.shot = shot
        target = shot
    }

    /// The height he sits at, a little way into the top window.
    public var seat: Double { Pile.top(press: press) - 0.045 }
    public var isSettled: Bool { mode == .seated }
    public var isAirborne: Bool { mode == .airborne }
    /// His eyes, looking where he's looking.
    public var gaze: Eyes { Eyes(points: eyes.points.map { $0 + look }, pens: eyes.pens) }
    /// 1 when he touches something, 0 well above it. Used for his shadow.
    public var contact: Double {
        mode == .airborne || mode == .waiting ? min(1, max(0, 1 - (y - (x > 1 ? 0 : seat)) * 3)) : 1
    }

    /// The middle of him, in the same points as `shot`.
    public var center: SIMD2<Double> {
        let scale = shot.scale * (1 - 0.4 * shot.spread)
        return [shot.x + (x - shot.spread * 1.04) * scale * cos(shot.yaw), shot.floor + (y + 0.87) * scale]
    }

    /// Is this point on him?
    public func contains(_ point: SIMD2<Double>) -> Bool {
        let scale = shot.scale * (1 - 0.4 * shot.spread), d = (point - center) / scale / SIMD2(0.95, 0.84)
        return dot(d, d) < 1
    }

    /// True when another frame would look the same as this one, so nothing needs drawing.
    public var isAtRest: Bool {
        guard mode == .seated, held == nil, blinkTime > 0.2 else { return false }
        let moving = max(abs(vPress), abs(vSquash), abs(vLean), abs(squash), abs(leanX))
        guard moving < 0.002, abs(press - (at == .pile ? 1 : 0)) < 0.002 else { return false }
        guard distance(look, glance) < 0.05, abs(eyes.pens.x - pose.eyes.pens.x) < 0.05,
              zip(eyes.points, pose.eyes.points).allSatisfy({ distance($0, $1) < 0.05 }) else { return false }
        return shot == target
    }

    // MARK: What he's asked to do

    /// He falls in from above.
    public mutating func drop() {
        guard mode == .waiting else { return }
        if calm { return settle(on: .pile) }
        mode = .airborne
        vy = -3
    }

    public mutating func hop(to seat: Seat, height: Double = 0.8) {
        if calm { return settle(on: seat) }
        switch mode {
        case .waiting, .airborne: next = (seat, height)  // he can't turn round in mid-air
        case .seated, .crouching:
            mode = .crouching
            crouch = 0.2
            destination = seat
            self.height = height
        }
    }

    /// Glides to a new place. Can be called again halfway.
    public mutating func aim(_ shot: Shot) {
        target = shot
        if calm { self.shot = shot; velocity = .zero }
    }

    /// Straight to a new place, for the first time he's shown or when the displays change.
    public mutating func cut(to shot: Shot) {
        self.shot = shot
        target = shot
        velocity = .zero
    }

    /// The window under him moved. He goes with it at once, and wobbles because he's heavy.
    public mutating func carry(by d: SIMD2<Double>) {
        shot.values[0] += d.x; shot.values[1] += d.y
        target.values[0] += d.x; target.values[1] += d.y
        guard !calm, mode == .seated else { return }
        vLean = max(-4, min(4, vLean - d.x / shot.scale * 5))
        vSquash = max(-2, min(2, vSquash + d.y / shot.scale * 3))
    }

    /// Someone is dragging him, by this many points. He leans, and stays where he is.
    public mutating func pull(x: Double, y: Double) {
        guard mode == .seated else { return }
        func rubber(_ v: Double, _ most: Double) -> Double {
            (v < 0 ? -1 : 1) * most * (1 - 1 / (abs(v) * 0.8 / most + 1))
        }
        held = (rubber(x / shot.scale, 0.62), 0.05 - rubber(y / shot.scale, 0.2))
    }

    /// Returns true if that was a real try, not just a click.
    public mutating func letGo() -> Bool {
        defer { held = nil }
        guard let held else { return false }
        return abs(held.lean) + abs(held.squash) > 0.1
    }

    /// He shakes it off.
    public mutating func refuse() {
        if !calm { vLean += 5 }
    }

    public mutating func blink() {
        if !calm, pose.blinks { blinkTime = 0 }
    }

    // MARK: Time

    /// Moves everything on by `seconds`. Returns how hard he landed, or 0 if he didn't.
    @discardableResult
    public mutating func step(_ seconds: Double) -> Double {
        let dt = min(max(seconds, 0), 0.05)  // after a long pause, carry on from where he was
        if calm {
            shot = target
            eyes = pose.eyes
            look = glance
            return 0
        }
        var landing = 0.0
        let pieces = max(1, Int((dt / 0.004).rounded(.up)))
        for _ in 0..<pieces { landing = max(landing, move(dt / Double(pieces))) }
        see(dt)
        return landing
    }

    private mutating func move(_ dt: Double) -> Double {
        let onPile = at == .pile && (mode == .seated || mode == .crouching)
        vPress += (170 * ((onPile ? 1 : 0) - press) - 9.5 * vPress) * dt
        press = max(-0.6, min(2, press + vPress * dt))

        let squashTo = mode == .crouching ? 0.2 : held?.squash ?? 0
        vSquash += ((held == nil ? 230 : 260) * (squashTo - squash) - (held == nil ? 11 : 24) * vSquash) * dt
        squash = max(-0.24, min(0.4, squash + vSquash * dt))
        vLean += ((held == nil ? 150 : 260) * ((held?.lean ?? 0) - leanX) - (held == nil ? 6.5 : 24) * vLean) * dt
        leanX += vLean * dt

        // Critically damped, so the camera never overshoots.
        let speed = 2 * Double.pi / 0.62
        velocity += (speed * speed * (target.values - shot.values) - 2 * speed * velocity) * dt
        shot.values += velocity * dt
        if (abs(velocity) .< 0.02) == SIMDMask(repeating: true),
           (abs(target.values - shot.values) .< 0.0008) == SIMDMask(repeating: true) {
            shot = target
            velocity = .zero
        }

        var landing = 0.0
        if mode == .crouching {
            crouch -= dt
            if crouch <= 0 { leap() }
        } else if mode == .airborne {
            vy -= Self.gravity * dt
            x += vx * dt; y += vy * dt; z += vz * dt
            roll = -vx * 0.045 * max(-1, min(1, vy / 4))
            if vy < 0, y <= (destination == .floor ? 0 : seat) { landing = land(-vy) }
        }
        if at == .pile, mode == .seated || mode == .crouching { y = seat }
        return landing
    }

    private mutating func leap() {
        let goal = destination == .floor ? Self.besideThePile : 0, ground = destination == .floor ? 0 : Pile.top(press: 0)
        let peak = max(y, ground) + height
        vy = (2 * Self.gravity * (peak - y)).squareRoot()
        let time = vy / Self.gravity + (2 * (peak - ground) / Self.gravity).squareRoot()
        vx = (goal - x) / time
        vz = ((destination == .floor ? 0.3 : 0) - z) / time
        vSquash = -2.4
        if destination == .floor { vPress = -5 }
        mode = .airborne
    }

    private mutating func land(_ speed: Double) -> Double {
        vx = 0; vy = 0; vz = 0; roll = 0
        vSquash += min(speed * 0.62, 5.6)
        if destination == .pile { vPress += min(speed * 1.25, 12) }
        sit(destination)
        if let (seat, height) = next {
            next = nil
            if seat != at { hop(to: seat, height: height) }
        }
        return speed
    }

    private mutating func sit(_ seat: Seat) {
        mode = .seated
        at = seat
        destination = seat
        x = seat == .floor ? Self.besideThePile : 0
        z = seat == .floor ? z : 0
        y = seat == .floor ? 0 : self.seat
    }

    private mutating func settle(on seat: Seat) {
        press = seat == .pile ? 1 : 0
        squash = 0; leanX = 0; roll = 0; vPress = 0; vSquash = 0; vLean = 0
        z = seat == .floor ? 0.3 : 0
        next = nil
        sit(seat)
        eyes = pose.eyes
    }

    private mutating func see(_ dt: Double) {
        let k = 1 - exp(-dt * 16)
        let goal = pose.eyes
        for i in eyes.points.indices { eyes.points[i] += (goal.points[i] - eyes.points[i]) * k }
        eyes.pens += (goal.pens - eyes.pens) * k
        look += (glance - look) * (1 - exp(-dt * 8))
        blinkTime += dt
        let b = blinkTime / 0.17
        openness = b < 1 && pose.blinks ? 0.1 + 0.9 * abs(b * 2 - 1) : 1
    }
}

private func abs(_ v: SIMD16<Double>) -> SIMD16<Double> { v.replacing(with: -v, where: v .< 0) }
