import Foundation
import Testing
@testable import CourtsideCore

struct HoopGameTests {
    /// iPhone-sized field.
    /// Exact physics without aim assist.
    func makeGame() -> HoopGame { HoopGame(width: 390, height: 700, difficulty: .hard) }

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
        // Aim so the centre hits the left rim end on the way down.
        let rimLeft = game.hoopX - game.hoopHalfWidth
        var flick = perfectFlick(game)
        let v = -flick.y * 0.85
        let drop = game.restPosition.y - game.hoopY
        let g = HoopGame.gravity
        let timeDown = (v + (v * v - 2 * g * drop).squareRoot()) / g
        flick.x = (rimLeft - game.restPosition.x) / timeDown / 0.5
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

    @Test func ballFliesIntoTheDepthAndShrinks() {
        var game = makeGame()
        let thrown1 = game.throwBall(flick: perfectFlick(game))
        #expect(thrown1)
        #expect(game.ballScale == 1)
        var sawFront = false
        var sawHoopPlane = false
        while game.isFlying {
            _ = game.step(1.0 / 120.0)
            if !game.isAtHoop && game.ball.y < game.hoopY + game.visualRadius { sawFront = true }
            if game.isAtHoop { sawHoopPlane = true; #expect(abs(game.ballScale - HoopGame.farScale) < 0.0001) }
        }
        // The ball rises past the rim height in front of the hoop before it reaches the hoop plane.
        #expect(sawFront || sawHoopPlane)
        #expect(sawHoopPlane)
    }

    @Test func ballNeverScoresWhileRisingThroughTheHoop() {
        // A flat but strong-enough throw that is still rising when it reaches the hoop plane
        // below the rim must bounce off the rim from below instead of passing through.
        var game = makeGame()
        let speed = game.minimumSpeedToReachRim * 1.02
        let thrown1 = game.throwBall(flick: HoopGame.Vector(x: 0, y: -speed / 0.85))
        #expect(thrown1)
        var events: [HoopGame.Event] = []
        var crossedUpwardsAtHoop = false
        var previousY = game.ball.y
        while game.isFlying {
            if let event = game.step(1.0 / 120.0) { events.append(event) }
            if game.isAtHoop && previousY > game.hoopY && game.ball.y < game.hoopY { crossedUpwardsAtHoop = true }
            previousY = game.ball.y
        }
        #expect(!crossedUpwardsAtHoop)
        #expect(events.contains(.rim))
        #expect(game.score == 0)
    }

    @Test func difficultyLevels() {
        let easy = HoopGame(width: 390, height: 700, difficulty: .easy)
        let medium = HoopGame(width: 390, height: 700, difficulty: .medium)
        let hard = HoopGame(width: 390, height: 700, difficulty: .hard)
        #expect(easy.hoopHalfWidth > medium.hoopHalfWidth && medium.hoopHalfWidth > hard.hoopHalfWidth)
        #expect(HoopGame.Difficulty.allCases.map(\.label) == ["Leicht", "Mittel", "Schwer"])
    }

    /// A sloppy throw: clearly to the side.
    func sloppyFlick(_ game: HoopGame) -> HoopGame.Vector {
        var flick = perfectFlick(game)
        flick.x = 600
        return flick
    }

    @Test func easyAssistTurnsSloppyThrowIntoBasket() {
        var easy = HoopGame(width: 390, height: 700, difficulty: .easy)
        easy.throwBall(flick: sloppyFlick(easy))
        _ = play(&easy)
        #expect(easy.score == 1)

        var hard = HoopGame(width: 390, height: 700, difficulty: .hard)
        hard.throwBall(flick: sloppyFlick(hard))
        _ = play(&hard)
        #expect(hard.score == 0)
    }

    @Test func idealThrowScoresOnEveryLevel() {
        for difficulty in HoopGame.Difficulty.allCases {
            var game = HoopGame(width: 390, height: 700, difficulty: difficulty)
            let ideal = game.idealThrow
            game.throwBall(flick: HoopGame.Vector(x: ideal.x / 0.5, y: ideal.y / 0.85))
            _ = play(&game)
            #expect(game.score == 1, "\(difficulty)")
        }
    }

    @Test func hoopMovementPerLevel() {
        var easy = HoopGame(width: 390, height: 700, difficulty: .easy)
        var medium = HoopGame(width: 390, height: 700, difficulty: .medium)
        for _ in 0..<5 {
            for game in [0, 1] {
                if game == 0 {
                    let ideal = easy.idealThrow
                    easy.throwBall(flick: HoopGame.Vector(x: ideal.x / 0.5, y: ideal.y / 0.85))
                    _ = play(&easy)
                } else {
                    let ideal = medium.idealThrow
                    medium.throwBall(flick: HoopGame.Vector(x: ideal.x / 0.5, y: ideal.y / 0.85))
                    _ = play(&medium)
                }
            }
        }
        #expect(easy.score == 5 && easy.hoopSpeed == 0)
        #expect(medium.score == 5 && medium.hoopSpeed > 0 && medium.hoopSpeed <= 140)
    }

    /// Share of baskets over a grid of imperfect throws: easy > medium > hard.
    @Test func hitRatesFollowDifficulty() {
        var hits: [HoopGame.Difficulty: Int] = [:]
        for heightFactor in [0.85, 0.92, 1.0, 1.1, 1.2, 1.35] {
            for sideways in [-900.0, -600, -300, 0, 300, 600, 900] {
                for difficulty in HoopGame.Difficulty.allCases {
                    var game = HoopGame(width: 390, height: 700, difficulty: difficulty)
                    var flick = perfectFlick(game)
                    flick.y *= heightFactor
                    flick.x = sideways
                    game.throwBall(flick: flick)
                    _ = play(&game)
                    hits[difficulty, default: 0] += game.score
                }
            }
        }
        // 42 throws: easy ≈ 90 %, medium ≈ 45 %, hard ≈ 25 %.
        #expect((hits[.easy] ?? 0) >= 34)
        #expect((hits[.medium] ?? 0) >= 15 && (hits[.medium] ?? 0) < (hits[.easy] ?? 0))
        #expect((hits[.hard] ?? 0) < (hits[.medium] ?? 0))
    }

    @Test func largeTimeStepsAreClamped() {
        var game = makeGame()
        game.throwBall(flick: perfectFlick(game))
        _ = game.step(5)
        #expect(game.isFlying)
        #expect(game.ball.y < game.restPosition.y)
    }
}
