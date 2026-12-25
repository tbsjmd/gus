import Testing
import simd
@testable import GusKit

@Suite("How Gus moves")
struct GusBodyTests {
    static let here = Shot(x: 600, floor: 80, scale: 120, turn: 0, yaw: -0.3, pitch: 0.15, background: [0.7, 0.63, 0.85])
    static let there = Shot(x: 1200, floor: -40, scale: 40, turn: 0.6, yaw: 0.2, pitch: 0.2, background: [0.9, 0.9, 0.5])

    /// Runs the body for a while and returns the hardest landing on the way.
    @discardableResult
    static func run(_ body: inout GusBody, seconds: Double, frame: Double = 1.0 / 60) -> Double {
        var hardest = 0.0
        for _ in 0..<Int((seconds / frame).rounded()) { hardest = max(hardest, body.step(frame)) }
        return hardest
    }

    static func seated() -> GusBody {
        var body = GusBody(shot: here)
        body.drop()
        run(&body, seconds: 4)
        return body
    }

    @Test func fallsOntoThePileAndSettles() {
        var body = GusBody(shot: Self.here)
        #expect(!body.isAtRest)
        body.drop()
        let landing = Self.run(&body, seconds: 4)
        #expect(landing > 1)
        #expect(body.isSettled)
        #expect(abs(body.y - body.seat) < 0.001)
        #expect(abs(body.press - 1) < 0.01)
        #expect(abs(body.squash) < 0.005)
        #expect(body.isAtRest)
    }

    @Test func hopsOffForTheOwnerAndBackOn() {
        var body = Self.seated()
        body.hop(to: .floor)
        let landing = Self.run(&body, seconds: 4)
        #expect(landing > 1)
        #expect(body.x == GusBody.besideThePile)
        #expect(body.y == 0)
        #expect(abs(body.press) < 0.02)
        body.hop(to: .pile)
        Self.run(&body, seconds: 4)
        #expect(body.x == 0)
        #expect(abs(body.press - 1) < 0.01)
    }

    @Test func aHopAskedForInMidAirHappensAfterHeLands() {
        var body = Self.seated()
        body.hop(to: .floor)
        Self.run(&body, seconds: 0.5)
        #expect(body.isAirborne)
        body.hop(to: .pile)
        Self.run(&body, seconds: 5)
        #expect(body.x == 0)
        #expect(body.isSettled)
    }

    @Test func pullingLeansHimButNeverMovesHim() {
        var body = Self.seated()
        body.pull(x: 900, y: 300)
        Self.run(&body, seconds: 1)
        #expect(body.leanX > 0.2)
        #expect(body.leanX < 0.7)
        #expect(body.x == 0)
        let tried = body.letGo()
        #expect(tried)
        Self.run(&body, seconds: 4)
        #expect(abs(body.leanX) < 0.005)
        #expect(body.x == 0)
    }

    @Test func aTouchIsNotAPull() {
        var body = Self.seated()
        body.pull(x: 1, y: 0)
        let tried = body.letGo()
        #expect(!tried)
    }

    @Test func theCameraGlidesWithoutJumpingOrOvershooting() {
        var body = Self.seated()
        body.aim(Self.there)
        var last = body.shot.x, biggestStep = 0.0, furthest = last
        for i in 0..<240 {
            if i == 12 { body.aim(Self.here) }  // changed our mind halfway
            if i == 24 { body.aim(Self.there) }
            body.step(1.0 / 60)
            biggestStep = max(biggestStep, abs(body.shot.x - last))
            last = body.shot.x
            furthest = max(furthest, last)
        }
        #expect(biggestStep < 60)
        #expect(furthest < 1201)
        #expect(abs(body.shot.x - 1200) < 0.5)
        #expect(abs(body.shot.scale - 40) < 0.1)
        #expect(body.isAtRest)
    }

    @Test func movingTheWindowTakesTheCameraWithItAtOnce() {
        var body = Self.seated()
        body.carry(by: [40, -25])
        #expect(body.shot.x == 640)
        #expect(body.shot.floor == 55)
        body.step(1.0 / 60)
        #expect(body.leanX < 0)  // he leans back, because he's heavy
        #expect(abs(body.shot.x - 640) < 0.001)
    }

    @Test func calmMeansNoBouncing() {
        var body = GusBody(shot: Self.here)
        body.calm = true
        body.drop()
        #expect(body.isSettled)
        #expect(body.press == 1)
        body.hop(to: .floor)
        #expect(body.x == GusBody.besideThePile)
        body.aim(Self.there)
        #expect(body.shot.x == 1200)
        body.step(1.0 / 60)
        #expect(body.squash == 0)
        #expect(body.isAtRest)
    }

    @Test func aLongPauseDoesNoHarm() {
        var body = Self.seated()
        body.aim(Self.there)
        body.hop(to: .floor)
        body.step(30)
        Self.run(&body, seconds: 5)
        #expect(body.y == 0)
        #expect(body.squash.isFinite && body.press.isFinite && body.shot.x.isFinite)
        #expect(body.isAtRest)
    }

    @Test func hisEyesChangeAndHeBlinksOnlyWhenTheyAreOpen() {
        var body = Self.seated()
        body.pose = .hold
        Self.run(&body, seconds: 1)
        #expect(distance(body.eyes.points[1], EyePose.hold.eyes.points[1]) < 0.01)
        body.blink()
        Self.run(&body, seconds: 0.08)
        #expect(body.openness < 0.5)
        #expect(!body.isAtRest)
        Self.run(&body, seconds: 0.3)
        #expect(body.openness == 1)
        body.pose = .asleep
        Self.run(&body, seconds: 1)
        body.blink()
        Self.run(&body, seconds: 0.08)
        #expect(body.openness == 1)
    }

    @Test func thePileSwellsWhenHeGetsOff() {
        #expect(Pile.top(press: 0) > Pile.top(press: 1) + 0.2)
        #expect(Pile.top(press: 1) > 0.7)
    }

    @Test func youCanOnlyGrabHimWhereHeIs() {
        let body = Self.seated()
        #expect(body.contains(body.center))
        #expect(!body.contains(body.center + [130, 0]))
        #expect(!body.contains([Self.here.x, Self.here.floor]))  // that's the pile
    }

    @Test func aCutIsInstant() {
        var body = Self.seated()
        body.cut(to: Self.there)
        #expect(body.shot == Self.there)
        body.step(1.0 / 60)
        #expect(body.shot == Self.there)
    }

    /// "Back to my Mac" can be clicked while he's still hopping off.
    @Test func calledBackInMidAirHeEndsOnThePile() {
        var body = Self.seated()
        body.hop(to: .floor)
        while !body.isAirborne { body.step(1.0 / 60) }
        #expect(body.destination == .floor)
        body.hop(to: .pile)
        Self.run(&body, seconds: 5)
        #expect(body.destination == .pile)
        #expect(body.x == 0)
    }
}
