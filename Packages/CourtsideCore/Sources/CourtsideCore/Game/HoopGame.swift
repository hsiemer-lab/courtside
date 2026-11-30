import Foundation

/// Physics of the "Courtside Shootout" mini game: flick the ball into a hoop that starts
/// moving after a few baskets. Coordinates in points, y grows downwards (like the screen).
public struct HoopGame: Sendable, Equatable {
    public struct Vector: Sendable, Equatable {
        public var x: Double
        public var y: Double

        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public enum Event: Sendable, Equatable {
        case scored
        case rim
        case missed
    }

    public static let gravity = 2400.0
    public static let maxThrowSpeed = 2600.0
    /// The hoop starts moving after this many baskets.
    public static let movingHoopFrom = 3

    public let width: Double
    public let height: Double
    public let ballRadius: Double
    public let hoopHalfWidth: Double
    public let hoopY: Double

    public private(set) var ball: Vector
    public private(set) var velocity = Vector(x: 0, y: 0)
    public private(set) var isFlying = false
    public private(set) var spin = 0.0
    public private(set) var hoopX: Double
    public private(set) var score = 0
    private var hoopDirection = 1.0
    private var scoredThisThrow = false

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
        ballRadius = max(18, min(width, height) * 0.065)
        hoopHalfWidth = ballRadius * 1.9
        hoopY = height * 0.27
        hoopX = width / 2
        ball = Vector(x: width / 2, y: height * 0.82)
    }

    public var restPosition: Vector { Vector(x: width / 2, y: height * 0.82) }

    /// Current horizontal hoop speed in points per second.
    public var hoopSpeed: Double {
        score < Self.movingHoopFrom ? 0 : min(60 + Double(score - Self.movingHoopFrom) * 15, 240)
    }

    /// Throws the ball with the flick velocity of the gesture. Returns false if the ball is
    /// already in the air or the flick does not go upwards.
    @discardableResult
    public mutating func throwBall(flick: Vector) -> Bool {
        guard !isFlying, flick.y < -300 else { return false }
        let vy = max(flick.y * 0.85, -Self.maxThrowSpeed)
        let vx = min(max(flick.x * 0.5, -900), 900)
        velocity = Vector(x: vx, y: vy)
        isFlying = true
        scoredThisThrow = false
        return true
    }

    /// Advances the simulation by `dt` seconds and returns what happened, if anything.
    public mutating func step(_ dt: Double) -> Event? {
        let dt = min(max(dt, 0), 1.0 / 30.0)
        moveHoop(dt)
        guard isFlying else { return nil }

        let previous = ball
        velocity.y += Self.gravity * dt
        ball.x += velocity.x * dt
        ball.y += velocity.y * dt
        spin += velocity.x * dt / ballRadius

        var event: Event?

        // Side walls.
        if ball.x < ballRadius {
            ball.x = ballRadius
            velocity.x = abs(velocity.x) * 0.7
        } else if ball.x > width - ballRadius {
            ball.x = width - ballRadius
            velocity.x = -abs(velocity.x) * 0.7
        }

        // Rim ends act as round obstacles.
        for rimX in [hoopX - hoopHalfWidth, hoopX + hoopHalfWidth] {
            let dx = ball.x - rimX
            let dy = ball.y - hoopY
            let distance = (dx * dx + dy * dy).squareRoot()
            let minDistance = ballRadius + 3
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

        // Basket: the centre crosses the rim line downwards between the rim ends.
        if !scoredThisThrow, velocity.y > 0, previous.y < hoopY, ball.y >= hoopY,
           abs(ball.x - hoopX) < hoopHalfWidth - ballRadius * 0.4 {
            scoredThisThrow = true
            score += 1
            event = .scored
        }

        // Throw over: the ball left the screen at the bottom.
        if ball.y - ballRadius > height {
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
    /// Upward start speed that just reaches the rim height from the rest position.
    public var minimumSpeedToReachRim: Double {
        (2 * Self.gravity * (restPosition.y - hoopY)).squareRoot()
    }
}
