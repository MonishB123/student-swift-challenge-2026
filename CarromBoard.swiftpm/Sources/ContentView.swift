import SwiftUI
import RealityKit

struct ContentView: View {
    @StateObject private var gameManager = GameManager()
    @StateObject private var carromScene = CarromScene()

    var body: some View {
        ZStack {
            // Background
            Color.black.ignoresSafeArea()

            switch gameManager.gameState {
            case .menu:
                MenuView(gameManager: gameManager)

            case .gameOver(let winner):
                GameOverView(winner: winner, gameManager: gameManager)

            default:
                // Game view with RealityKit
                GameView(gameManager: gameManager, carromScene: carromScene)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Menu View

struct MenuView: View {
    @ObservedObject var gameManager: GameManager

    var body: some View {
        VStack(spacing: 40) {
            Spacer()

            // Title
            VStack(spacing: 8) {
                Text("CARROM")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundColor(.white)

                Text("BOARD")
                    .font(.system(size: 48, weight: .light, design: .rounded))
                    .foregroundColor(.gray)
            }

            Spacer()

            // Game mode info
            VStack(spacing: 12) {
                HStack(spacing: 20) {
                    PlayerIcon(player: .player1)
                    Text("VS")
                        .font(.headline)
                        .foregroundColor(.gray)
                    PlayerIcon(player: .player2)
                }

                Text("2 Player Local")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            // Start button
            Button(action: {
                HapticsManager.shared.playSelectionFeedback()
                gameManager.startGame()
            }) {
                HStack {
                    Image(systemName: "play.fill")
                    Text("Start Game")
                }
                .font(.title2.bold())
                .foregroundColor(.black)
                .padding(.horizontal, 48)
                .padding(.vertical, 16)
                .background(Color.white)
                .cornerRadius(16)
            }

            Spacer()

            // Instructions
            VStack(spacing: 8) {
                Text("How to Play")
                    .font(.headline)
                    .foregroundColor(.white)

                Text("Flick the striker to pocket your coins")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text("First to \(GameManager.winningScore) points wins!")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()
        }
        .padding()
    }
}

// MARK: - Player Icon

struct PlayerIcon: View {
    let player: Player

    var body: some View {
        VStack(spacing: 4) {
            Circle()
                .fill(player == .player1 ? Color.white : Color(white: 0.15))
                .frame(width: 50, height: 50)
                .overlay(
                    Circle()
                        .stroke(Color.gray, lineWidth: 2)
                )

            Text(player.displayName)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - Game View

struct GameView: View {
    @ObservedObject var gameManager: GameManager
    @ObservedObject var carromScene: CarromScene
    @State private var cameraDistance: Float = 0.5
    @State private var cameraAngle: Float = 0

    var body: some View {
        ZStack {
            // RealityKit view
            CarromRealityView(
                carromScene: carromScene,
                gameManager: gameManager,
                cameraDistance: $cameraDistance,
                cameraAngle: $cameraAngle
            )
            .ignoresSafeArea()

            // HUD overlay
            HUDOverlay(gameManager: gameManager)

            // Turn indicator overlay
            if gameManager.showTurnIndicator {
                TurnIndicatorOverlay(player: gameManager.currentPlayer)
            }

            // Scoring popup
            if case .scoring(let points) = gameManager.gameState {
                ScoringPopup(points: points)
            }
        }
        .onAppear {
            carromScene.setupScene(with: gameManager)
        }
    }
}

// MARK: - Carrom Reality View

struct CarromRealityView: View {
    @ObservedObject var carromScene: CarromScene
    @ObservedObject var gameManager: GameManager
    @Binding var cameraDistance: Float
    @Binding var cameraAngle: Float

    @State private var dragLocation: CGPoint = .zero
    @State private var isDragging = false
    @State private var strikerXOffset: Float = 0

    var body: some View {
        GeometryReader { geometry in
            RealityView { content in
                // Add the root entity to the scene
                content.add(carromScene.rootEntity)

                // Setup camera position
                let cameraEntity = PerspectiveCamera()
                cameraEntity.camera.fieldOfViewInDegrees = 60
                updateCameraPosition(cameraEntity)
                content.add(cameraEntity)

            } update: { content in
                // Update scene based on game state
                updateScene(content)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        handleDragChanged(value, in: geometry.size)
                    }
                    .onEnded { value in
                        handleDragEnded(value, in: geometry.size)
                    }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { scale in
                        cameraDistance = max(0.2, min(1.0, cameraDistance / Float(scale)))
                    }
            )
        }
    }

    private func updateCameraPosition(_ camera: PerspectiveCamera) {
        let x = sin(cameraAngle) * cameraDistance
        let z = cos(cameraAngle) * cameraDistance
        let y = cameraDistance * 0.8

        camera.position = SIMD3<Float>(x, y, z)
        camera.look(at: SIMD3<Float>(0, 0, 0), from: camera.position, relativeTo: nil)
    }

    private func updateScene(_ content: RealityViewContent) {
        // Handle state-specific updates
        switch gameManager.gameState {
        case .setup:
            carromScene.setupScene(with: gameManager)

        case .nextTurn:
            carromScene.resetStrikerPosition(for: gameManager.currentPlayer)

        default:
            break
        }
    }

    private func handleDragChanged(_ value: DragGesture.Value, in size: CGSize) {
        guard gameManager.gameState == .aiming else { return }

        if !isDragging {
            isDragging = true
            // Convert screen position to world position
            let startWorld = screenToWorld(value.startLocation, in: size)
            carromScene.startAiming(at: startWorld)
        }

        let currentWorld = screenToWorld(value.location, in: size)
        carromScene.updateAim(to: currentWorld)
    }

    private func handleDragEnded(_ value: DragGesture.Value, in size: CGSize) {
        guard isDragging else { return }
        isDragging = false

        if carromScene.shoot() {
            HapticsManager.shared.playFlickFeedback()
            gameManager.startShooting()
            carromScene.resetSettlementTracking()

            // Wait for physics to settle using the settlement detection
            carromScene.waitForPhysicsSettlement {
                checkPocketsAndEndTurn()
            }
        } else {
            carromScene.cancelAiming()
        }
    }

    private func screenToWorld(_ point: CGPoint, in size: CGSize) -> SIMD3<Float> {
        // Simplified screen to world conversion
        // Maps screen coordinates to board coordinates
        let normalizedX = Float((point.x / size.width) - 0.5) * 2.0
        let normalizedZ = Float((point.y / size.height) - 0.5) * 2.0

        let boardSize = CarromEntities.boardSize
        return SIMD3<Float>(
            normalizedX * boardSize * 0.4,
            CarromEntities.boardThickness / 2,
            normalizedZ * boardSize * 0.4
        )
    }

    private func checkPocketsAndEndTurn() {
        // Check for pocketed coins
        let pocketedIds = carromScene.checkPockets()
        var pocketedAny = false

        for id in pocketedIds {
            gameManager.pocketCoin(id)
            carromScene.removeCoin(id: id)
            HapticsManager.shared.playPocketFeedback()
            pocketedAny = true
        }

        // Check if striker was pocketed
        if carromScene.checkStrikerPocketed() {
            gameManager.pocketStriker()
            HapticsManager.shared.playFoulFeedback()
        }

        gameManager.checkTurnEnd(pocketedAny: pocketedAny)
    }
}

// MARK: - HUD Overlay

struct HUDOverlay: View {
    @ObservedObject var gameManager: GameManager

    var body: some View {
        VStack {
            HStack {
                // Player 1 score
                ScoreView(
                    player: .player1,
                    score: gameManager.player1Score,
                    isCurrentTurn: gameManager.currentPlayer == .player1
                )

                Spacer()

                // Current turn indicator
                CurrentTurnIndicator(player: gameManager.currentPlayer)

                Spacer()

                // Player 2 score
                ScoreView(
                    player: .player2,
                    score: gameManager.player2Score,
                    isCurrentTurn: gameManager.currentPlayer == .player2
                )
            }
            .padding()

            Spacer()

            // Aiming instructions
            if gameManager.gameState == .aiming {
                Text("Drag to aim, release to shoot")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(8)
                    .background(Color.black.opacity(0.6))
                    .cornerRadius(8)
                    .padding(.bottom, 40)
            }
        }
    }
}

// MARK: - Score View

struct ScoreView: View {
    let player: Player
    let score: Int
    let isCurrentTurn: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(player == .player1 ? Color.white : Color(white: 0.15))
                .frame(width: 24, height: 24)
                .overlay(
                    Circle()
                        .stroke(isCurrentTurn ? Color.yellow : Color.gray, lineWidth: isCurrentTurn ? 2 : 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(player.displayName)
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text("\(score)")
                    .font(.title2.bold())
                    .foregroundColor(.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.8))
        .cornerRadius(12)
    }
}

// MARK: - Current Turn Indicator

struct CurrentTurnIndicator: View {
    let player: Player

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "gamecontroller.fill")
                .foregroundColor(.yellow)

            Text("\(player.displayName)'s Turn")
                .font(.headline)
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.8))
        .cornerRadius(12)
    }
}

// MARK: - Turn Indicator Overlay

struct TurnIndicatorOverlay: View {
    let player: Player

    var body: some View {
        VStack {
            Text("Your Turn")
                .font(.largeTitle.bold())
                .foregroundColor(.white)

            Text(player.displayName)
                .font(.title2)
                .foregroundColor(.secondary)
        }
        .padding(40)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.black.opacity(0.85))
        )
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: - Scoring Popup

struct ScoringPopup: View {
    let points: Int

    @State private var scale: CGFloat = 1.2

    var body: some View {
        Text("+\(points)")
            .font(.system(size: 64, weight: .bold))
            .foregroundColor(.yellow)
            .scaleEffect(scale)
            .onAppear {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    scale = 1.0
                }
            }
    }
}

// MARK: - Game Over View

struct GameOverView: View {
    let winner: Player
    @ObservedObject var gameManager: GameManager

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            // Trophy
            Image(systemName: "trophy.fill")
                .font(.system(size: 80))
                .foregroundColor(.yellow)

            // Winner announcement
            VStack(spacing: 8) {
                Text("\(winner.displayName)")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundColor(.white)

                Text("WINS!")
                    .font(.system(size: 36, weight: .light))
                    .foregroundColor(.gray)
            }

            // Final scores
            HStack(spacing: 40) {
                FinalScoreView(player: .player1, score: gameManager.player1Score, isWinner: winner == .player1)
                FinalScoreView(player: .player2, score: gameManager.player2Score, isWinner: winner == .player2)
            }

            Spacer()

            // Buttons
            VStack(spacing: 16) {
                Button(action: {
                    HapticsManager.shared.playSelectionFeedback()
                    gameManager.startGame()
                }) {
                    HStack {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Play Again")
                    }
                    .font(.title3.bold())
                    .foregroundColor(.black)
                    .padding(.horizontal, 32)
                    .padding(.vertical, 12)
                    .background(Color.white)
                    .cornerRadius(12)
                }

                Button(action: {
                    HapticsManager.shared.playSelectionFeedback()
                    gameManager.returnToMenu()
                }) {
                    Text("Main Menu")
                        .font(.headline)
                        .foregroundColor(.gray)
                }
            }

            Spacer()
        }
        .padding()
        .onAppear {
            HapticsManager.shared.playWinFeedback()
        }
    }
}

// MARK: - Final Score View

struct FinalScoreView: View {
    let player: Player
    let score: Int
    let isWinner: Bool

    var body: some View {
        VStack(spacing: 8) {
            Circle()
                .fill(player == .player1 ? Color.white : Color(white: 0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Circle()
                        .stroke(isWinner ? Color.yellow : Color.gray, lineWidth: isWinner ? 3 : 1)
                )

            Text(player.displayName)
                .font(.caption)
                .foregroundColor(.secondary)

            Text("\(score)")
                .font(.system(size: 36, weight: .bold))
                .foregroundColor(isWinner ? .yellow : .white)

            Text("points")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    ContentView()
}
