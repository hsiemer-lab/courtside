import Foundation
import Testing
@testable import CourtsideCore

struct HoopGameTests {
    /// iPhone-sized field.
    func makeGame() -> HoopGame { HoopGame(width: 390, height: 700) }

    /// Simulates until the throw is over and collects the events.
    func play(_ game: inout HoopGame, maxSteps: Int = 600) -> [HoopGame.Event] {
        var events: [HoopGame.Event] = []
        for _ in 0..<maxSteps {
            if let event = game.step(1.0 / 120.0) { events.append(event) }
            if !game.isFlying { break }
        }
        return events
    }

    /// Flick speed (before the 0.85 factor) that peaks a bit above the rim.
    func perfectFlick(_ game: HoopGame) -> HoopGame.Vector {
        HoopGame.Vector(x: 0, y: -(game.minimumSpeedToReachRim * 1.12) / 0.85)
    }

    @Test func straightThrowScores() {
        var game = makeGame()
        let thrown1 = game.throwBall(flick: perfectFlick(game))
        #expect(thrown1)
        let events = play(&game)
        #expect(events.contains(.scored))
        #expect(game.score == 1)
        #expect(!game.isFlying)
        #expect(game.ball == game.restPosition)
    }

    @Test func weakThrowMisses() {
        var game = makeGame()
        let thrown1 = game.throwBall(flick: HoopGame.Vector(x: 0, y: -900))
        #expect(thrown1)
        let events = play(&game)
        #expect(events.last == .missed)
        #expect(game.score == 0)
    }

    @Test func sidewaysThrowMisses() {
        var game = makeGame()
        var flick = perfectFlick(game)
        flick.x = 1400
        let thrown1 = game.throwBall(flick: flick)
        #expect(thrown1)
        _ = play(&game)
        #expect(game.score == 0)
    }

    @Test func downwardFlickAndDoubleThrowAreIgnored() {
        var game = makeGame()
        let thrown1 = game.throwBall(flick: HoopGame.Vector(x: 0, y: 500))
        #expect(!thrown1)
        let thrown2 = game.throwBall(flick: perfectFlick(game))
        #expect(thrown2)
        let thrown3 = game.throwBall(flick: perfectFlick(game))
        #expect(!thrown3)
    }

    @Test func ballBouncesOffTheRim() {
        var game = makeGame()
        // Aim the centre exactly at the left rim end.
        let rimLeft = game.hoopX - game.hoopHalfWidth
        let time = game.minimumSpeedToReachRim / HoopGame.gravity
        var flick = perfectFlick(game)
        flick.x = (rimLeft - game.restPosition.x) / (time * 0.9) / 0.5
        let thrown1 = game.throwBall(flick: flick)
        #expect(thrown1)
        let events = play(&game)
        #expect(events.contains(.rim))
    }

    @Test func hoopStartsMovingAfterThreeBaskets() {
        var game = makeGame()
        let start = game.hoopX
        for _ in 0..<3 {
            #expect(game.hoopSpeed == 0)
            game.throwBall(flick: perfectFlick(game))
            _ = play(&game)
        }
        #expect(game.score == 3)
        #expect(game.hoopSpeed > 0)
        for _ in 0..<60 { _ = game.step(1.0 / 60.0) }
        #expect(game.hoopX != start)
        // The hoop stays on screen.
        for _ in 0..<2000 { _ = game.step(1.0 / 60.0) }
        #expect(game.hoopX > game.hoopHalfWidth && game.hoopX < game.width - game.hoopHalfWidth)
    }

    @Test func largeTimeStepsAreClamped() {
        var game = makeGame()
        game.throwBall(flick: perfectFlick(game))
        _ = game.step(5)
        #expect(game.isFlying)
        #expect(game.ball.y < game.restPosition.y)
    }
}
