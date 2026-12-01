import SwiftUI
import Observation
import CourtsideCore

/// Round state of the "Courtside Shootout" easter egg.
@MainActor
@Observable
final class HoopGameModel {
    enum Phase: Equatable {
        case ready
        case playing(endsAt: Date)
        case finished
    }

    static let roundLength: TimeInterval = 30
    static let difficultyKey = "hoopDifficulty"

    static func bestScoreKey(_ difficulty: HoopGame.Difficulty) -> String { "hoopBestScore.\(difficulty.rawValue)" }

    var difficulty: HoopGame.Difficulty = HoopGame.Difficulty(rawValue: UserDefaults.standard.string(forKey: difficultyKey) ?? "") ?? .easy {
        didSet {
            UserDefaults.standard.set(difficulty.rawValue, forKey: Self.difficultyKey)
            bestScore = UserDefaults.standard.integer(forKey: Self.bestScoreKey(difficulty))
            game = HoopGame(width: game.width, height: game.height, difficulty: difficulty)
        }
    }

    private(set) var game = HoopGame(width: 390, height: 700)
    private(set) var phase: Phase = .ready
    private(set) var secondsLeft = Int(roundLength)
    private(set) var rimHits = 0
    private(set) var bestScore = 0
    private(set) var isNewBest = false

    @ObservationIgnored private var lastTick: Date?

    var isPlaying: Bool {
        if case .playing = phase { return true }
        return false
    }

    func configure(size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        guard abs(game.width - size.width) > 1 || abs(game.height - size.height) > 1 else { return }
        let score = game.score
        game = HoopGame(width: size.width, height: size.height, difficulty: difficulty)
        // Keep the score if the size changes mid-round (rotation is locked, but be safe).
        if score > 0 && isPlaying { phase = .finished }
    }

    init() {
        bestScore = UserDefaults.standard.integer(forKey: Self.bestScoreKey(difficulty))
        game = HoopGame(width: 390, height: 700, difficulty: difficulty)
    }

    func start() {
        game = HoopGame(width: game.width, height: game.height, difficulty: difficulty)
        phase = .playing(endsAt: Date().addingTimeInterval(Self.roundLength))
        secondsLeft = Int(Self.roundLength)
        isNewBest = false
        lastTick = nil
    }

    func flick(_ velocity: CGSize) {
        guard isPlaying else { return }
        game.throwBall(flick: HoopGame.Vector(x: velocity.width, y: velocity.height))
    }

    func tick(_ date: Date) {
        guard case .playing(let endsAt) = phase else { return }
        let dt = lastTick.map { date.timeIntervalSince($0) } ?? 0
        lastTick = date
        if game.step(dt) == .rim {
            rimHits += 1
        }
        secondsLeft = max(0, Int(endsAt.timeIntervalSince(date).rounded(.up)))
        if date >= endsAt {
            phase = .finished
            if game.score > bestScore {
                bestScore = game.score
                isNewBest = true
                UserDefaults.standard.set(bestScore, forKey: Self.bestScoreKey(difficulty))
            }
        }
    }
}

/// Mini game: flick the ball into the (later moving) hoop, 30 seconds per round.
struct HoopGameView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = HoopGameModel()

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(paused: !model.isPlaying)) { timeline in
                ZStack {
                    ArenaBackground(lineOpacity: 0.05)
                    court
                    hud
                }
                .onChange(of: timeline.date) { _, date in
                    model.tick(date)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onEnded { value in model.flick(value.velocity) }
            )
            .onAppear { model.configure(size: geometry.size) }
            .onChange(of: geometry.size) { _, size in model.configure(size: size) }
        }
        .ignoresSafeArea(edges: .bottom)
        .overlay { overlay }
        .sensoryFeedback(.success, trigger: model.game.score)
        .sensoryFeedback(.impact(weight: .light), trigger: model.rimHits)
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
    }

    // MARK: - Drawing

    private var court: some View {
        let game = model.game
        return Canvas { context, _ in
            let hoopX = game.hoopX
            let hoopY = game.hoopY
            let half = game.hoopHalfWidth

            // Backboard.
            let board = CGRect(x: hoopX - half * 1.7, y: hoopY - half * 2.3, width: half * 3.4, height: half * 2.1)
            context.fill(Path(roundedRect: board, cornerRadius: 4), with: .color(.white.opacity(0.10)))
            context.stroke(Path(roundedRect: board, cornerRadius: 4), with: .color(.white.opacity(0.85)), lineWidth: 3)
            let square = CGRect(x: hoopX - half * 0.6, y: board.maxY - half * 0.95, width: half * 1.2, height: half * 0.8)
            context.stroke(Path(square), with: .color(.white.opacity(0.85)), lineWidth: 2.5)

            // Net and rim.
            var net = Path()
            let netDepth = half * 1.4
            for index in 0...4 {
                let t = Double(index) / 4
                net.move(to: CGPoint(x: hoopX - half + 2 * half * t, y: hoopY))
                net.addLine(to: CGPoint(x: hoopX - half * 0.6 + 1.2 * half * t, y: hoopY + netDepth))
            }
            for row in 1...3 {
                let t = Double(row) / 3
                let y = hoopY + netDepth * t
                let inset = half * 0.4 * t
                net.move(to: CGPoint(x: hoopX - half + inset, y: y))
                net.addLine(to: CGPoint(x: hoopX + half - inset, y: y))
            }
            var rim = Path()
            rim.move(to: CGPoint(x: hoopX - half, y: hoopY))
            rim.addLine(to: CGPoint(x: hoopX + half, y: hoopY))

            // Copies of a GraphicsContext draw into the same canvas; avoids capturing the inout parameter.
            let canvas = context
            func drawBall() {
                let r = game.visualRadius
                var ballContext = canvas
                ballContext.translateBy(x: game.ball.x, y: game.ball.y)
                ballContext.rotate(by: .radians(game.spin))
                let image = ballContext.resolve(Image("AppLogo"))
                ballContext.draw(image, in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
            }
            func drawHoop() {
                canvas.stroke(net, with: .color(.white.opacity(0.7)), lineWidth: 1.5)
                canvas.stroke(rim, with: .color(Theme.scoreOrange), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }

            // Depth: in front of the hoop the ball covers it; in the hoop plane it drops
            // behind the front of the rim and the net.
            if game.isAtHoop {
                drawBall()
                drawHoop()
            } else {
                drawHoop()
                drawBall()
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - HUD and overlays

    private var hud: some View {
        VStack {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("PUNKTE")
                        .font(.caption.weight(.heavy).width(.condensed))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("\(model.game.score)")
                        .font(Theme.scoreboard(44, weight: .black))
                        .monospacedDigit()
                        .foregroundStyle(Theme.scoreOrange)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: model.game.score)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("ZEIT")
                        .font(.caption.weight(.heavy).width(.condensed))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("\(model.secondsLeft)")
                        .font(Theme.scoreboard(44, weight: .black))
                        .monospacedDigit()
                        .foregroundStyle(model.secondsLeft <= 5 && model.isPlaying ? .red : .white)
                }
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .padding(.leading, 12)
                .accessibilityLabel("Spiel schließen")
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            Spacer()
            if model.isPlaying && !model.game.isFlying {
                Label("Ball nach oben wischen", systemImage: "hand.draw")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.bottom, 24)
            }
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch model.phase {
        case .ready:
            card {
                CourtsideWordmark(size: 30, color: .white)
                Text("SHOOTOUT")
                    .font(Theme.scoreboard(38, weight: .black))
                    .foregroundStyle(Theme.scoreOrange)
                Text("30 Sekunden. Wisch den Ball in hohem Bogen in den Korb.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.85))
                difficultyPicker
                Text(difficultyHint)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.7))
                if model.bestScore > 0 {
                    Text("Bestwert (\(model.difficulty.label)): \(model.bestScore)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Button("Los geht's") { model.start() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        case .finished:
            card {
                Text(model.isNewBest ? "NEUER BESTWERT!" : "ABPFIFF")
                    .font(Theme.scoreboard(32, weight: .black))
                    .foregroundStyle(Theme.scoreOrange)
                Text("\(model.game.score)")
                    .font(Theme.scoreboard(72, weight: .black))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("Treffer")
                    .foregroundStyle(.white.opacity(0.8))
                Text("Bestwert (\(model.difficulty.label)): \(model.bestScore)")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white.opacity(0.7))
                difficultyPicker
                HStack {
                    Button("Schließen") { dismiss() }
                        .buttonStyle(.bordered)
                    Button("Nochmal") { model.start() }
                        .buttonStyle(.borderedProminent)
                }
                .controlSize(.large)
            }
        case .playing:
            EmptyView()
        }
    }

    private var difficultyPicker: some View {
        Picker("Schwierigkeit", selection: $model.difficulty) {
            ForEach(HoopGame.Difficulty.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var difficultyHint: String {
        switch model.difficulty {
        case .easy: "Großer Korb, starke Wurfhilfe, der Korb bleibt stehen."
        case .medium: "Etwas Wurfhilfe, ab dem 5. Treffer wandert der Korb."
        case .hard: "Keine Hilfe, ab dem 3. Treffer wandert der Korb immer schneller."
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 14) {
            content()
        }
        .padding(28)
        .frame(maxWidth: 340)
        .background(RoundedRectangle(cornerRadius: 24).fill(.ultraThinMaterial))
        .padding()
    }
}

#Preview {
    HoopGameView()
}
