import Foundation

/// Physics of the "Courtside Shootout" mini game.
///
/// Pseudo-3D like a free throw seen from behind the shooter: the ball starts close to the
/// camera and flies into the depth (`depth` 0 → 1) while it rises. It reaches the plane of
/// the hoop shortly before the top of its arc; only from then on it can touch the rim or
/// drop through it. Before that it passes *in front of* the hoop, so a ball can never go
/// through the basket from below. Coordinates in points, y grows downwards.
public struct HoopGame: Sendable, Equatable {
    public struct Vector: Sendable, Equatable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public enum Difficulty: String, CaseIterable, Sendable, Identifiable {
        case easy
        case medium
        case hard

        public var id: Self { self }

        public var label: String {
            switch self {
            case .easy: "Leicht"
            case .medium: "Mittel"
            case .hard: "Schwer"
            }
        }

        /// Half width of the rim relative to the ball radius at the hoop.
        var rimFactor: Double {
            switch self {
            case .easy: 2.7
            case .medium: 2.25
            case .hard: 1.9
            }
        }

        /// How much a throw is pulled towards the ideal arc, sideways and in height (0 = not at all).
        public var aimAssist: (sideways: Double, height: Double) {
            switch self {
            case .easy: (0.85, 0.7)
            case .medium: (0.8, 0.55)
            case .hard: (0, 0)
            }
        }

        /// The hoop starts moving after this many baskets (nil = never).
        public var movingHoopFrom: Int? {
            switch self {
            case .easy: nil
            case .medium: 5
            case .hard: 3
            }
        }

        var maxHoopSpeed: Double {
            switch self {
            case .easy: 0
            case .medium: 140
            case .hard: 240
            }
        }
    }

    public enum Event: Sendable, Equatable {
        case scored
        case rim
        case missed
    }

    public static let gravity = 2400.0
    public static let maxThrowSpeed = 2600.0
    /// Ball size at the hoop relative to its size at the player.
    public static let farScale = 0.55
    /// The ball reaches the hoop plane at this fraction of the time to the top of its arc.
    public static let hoopPlaneAtApexFraction = 0.8

    public let width: Double
    public let height: Double
    public let difficulty: Difficulty
    /// Radius of the ball at the player (depth 0).
    public let ballRadius: Double
    public let hoopHalfWidth: Double
    public let hoopY: Double

    public private(set) var ball: Vector
    public private(set) var velocity = Vector(x: 0, y: 0)
    public private(set) var isFlying = false
    public private(set) var spin = 0.0
    /// 0 = at the player, 1 = in the plane of the hoop.
    public private(set) var depth = 0.0
    public private(set) var hoopX: Double
    public private(set) var score = 0
    private var hoopDirection = 1.0
    private var scoredThisThrow = false
    private var flightTime = 0.0
    private var timeToHoopPlane = 1.0

    public init(width: Double, height: Double, difficulty: Difficulty = .medium) {
        self.width = width
        self.height = height
        self.difficulty = difficulty
        ballRadius = max(26, min(width, height) * 0.1)
        hoopHalfWidth = ballRadius * Self.farScale * difficulty.rimFactor
        hoopY = height * 0.3
        hoopX = width / 2
        ball = Vector(x: width / 2, y: height * 0.8)
    }

    public var restPosition: Vector { Vector(x: width / 2, y: height * 0.8) }

    /// Drawing scale of the ball for the current depth.
    public var ballScale: Double { 1 - (1 - Self.farScale) * depth }
    /// Radius to draw and to collide with.
    public var visualRadius: Double { ballRadius * ballScale }
    /// The ball is in the hoop plane: draw it behind the rim and the net.
    public var isAtHoop: Bool { depth >= 1 }

    /// Current horizontal hoop speed in points per second.
    public var hoopSpeed: Double {
        guard let from = difficulty.movingHoopFrom, score >= from else { return 0 }
        return min(60 + Double(score - from) * 15, difficulty.maxHoopSpeed)
    }

    /// Velocity whose arc peaks a little above the rim and drops through the centre of the hoop.
    public var idealThrow: Vector {
        let rise = restPosition.y - hoopY + ballRadius * 1.2
        let vy = -(2 * Self.gravity * rise).squareRoot()
        let drop = restPosition.y - hoopY
        let timeDown = (-vy + (vy * vy - 2 * Self.gravity * drop).squareRoot()) / Self.gravity
        return Vector(x: (hoopX - restPosition.x) / timeDown, y: vy)
    }

    /// Throws the ball with the flick velocity of the gesture. Returns false if the ball is
    /// already in the air or the flick does not go upwards.
    @discardableResult
    public mutating func throwBall(flick: Vector) -> Bool {
        guard !isFlying, flick.y < -300 else { return false }
        var vy = max(flick.y * 0.85, -Self.maxThrowSpeed)
        var vx = min(max(flick.x * 0.5, -900), 900)
        let assist = difficulty.aimAssist
        if assist.sideways > 0 || assist.height > 0 {
            let ideal = idealThrow
            vx += (ideal.x - vx) * assist.sideways
            vy += (ideal.y - vy) * assist.height
        }
        velocity = Vector(x: vx, y: vy)
        isFlying = true
        scoredThisThrow = false
        flightTime = 0
        depth = 0
        let timeToApex = -vy / Self.gravity
        timeToHoopPlane = max(0.2, timeToApex * Self.hoopPlaneAtApexFraction)
        return true
    }

    /// Advances the simulation by `dt` seconds and returns what happened, if anything.
    public mutating func step(_ dt: Double) -> Event? {
        let dt = min(max(dt, 0), 1.0 / 30.0)
        moveHoop(dt)
        guard isFlying else { return nil }

        let previous = ball
        flightTime += dt
        depth = min(1, flightTime / timeToHoopPlane)
        velocity.y += Self.gravity * dt
        ball.x += velocity.x * dt
        ball.y += velocity.y * dt
        spin += velocity.x * dt / ballRadius

        let radius = visualRadius
        var event: Event?

        // Side walls.
        if ball.x < radius {
            ball.x = radius
            velocity.x = abs(velocity.x) * 0.7
        } else if ball.x > width - radius {
            ball.x = width - radius
            velocity.x = -abs(velocity.x) * 0.7
        }

        if isAtHoop {
            let insideOpening = abs(ball.x - hoopX) < hoopHalfWidth - radius * 0.4

            // Too flat: the ball comes up under the hoop and hits the rim from below.
            if velocity.y < 0, previous.y > hoopY, ball.y - radius <= hoopY, abs(ball.x - hoopX) < hoopHalfWidth + radius {
                ball.y = hoopY + radius
                velocity.y = abs(velocity.y) * 0.35
                velocity.x *= 0.6
                event = .rim
            }

            // Rim ends act as round obstacles.
            for rimX in [hoopX - hoopHalfWidth, hoopX + hoopHalfWidth] {
                let dx = ball.x - rimX
                let dy = ball.y - hoopY
                let distance = (dx * dx + dy * dy).squareRoot()
                let minDistance = radius + 3
                if distance < minDistance, distance > 0 {
                    let nx = dx / distance
                    let ny = dy / distance
                    let along = velocity.x * nx + velocity.y * ny
                    if along < 0 {
                        velocity.x -= 1.6 * along * nx
                        velocity.y -= 1.6 * along * ny
                        event = .rim
                    }
                    ball.x = rimX + nx * minDistance
                    ball.y = hoopY + ny * minDistance
                }
            }

            // Basket: the centre crosses the rim line downwards inside the opening.
            if !scoredThisThrow, velocity.y > 0, previous.y < hoopY, ball.y >= hoopY, insideOpening {
                scoredThisThrow = true
                score += 1
                event = .scored
            }
        }

        // Throw over: the ball left the screen at the bottom.
        if ball.y - radius > height {
            let scored = scoredThisThrow
            resetBall()
            return scored ? event : .missed
        }
        return event
    }

    public mutating func resetBall() {
        ball = restPosition
        velocity = Vector(x: 0, y: 0)
        isFlying = false
        scoredThisThrow = false
        depth = 0
        flightTime = 0
    }

    private mutating func moveHoop(_ dt: Double) {
        let speed = hoopSpeed
        guard speed > 0 else { return }
        let margin = hoopHalfWidth * 1.7 + 12
        hoopX += hoopDirection * speed * dt
        if hoopX < margin {
            hoopX = margin
            hoopDirection = 1
        } else if hoopX > width - margin {
            hoopX = width - margin
            hoopDirection = -1
        }
    }
}

extension HoopGame {
    /// Upward start speed whose arc just reaches the rim height from the rest position.
    public var minimumSpeedToReachRim: Double {
        (2 * Self.gravity * (restPosition.y - hoopY)).squareRoot()
    }
}
