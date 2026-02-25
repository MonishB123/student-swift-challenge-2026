import RealityKit
import Combine
import UIKit

/// Manages the RealityKit scene for the Carrom game
@MainActor
class CarromScene: ObservableObject {

    // MARK: - Properties

    let rootEntity = Entity()
    var board: ModelEntity?
    var pockets: [ModelEntity] = []
    var coinEntities: [UUID: ModelEntity] = [:]
    var striker: ModelEntity?
    var aimLine: ModelEntity?
    var powerIndicator: ModelEntity?

    private var subscriptions = Set<AnyCancellable>()

    // Aiming state
    @Published var isAiming = false
    @Published var aimDirection: SIMD3<Float> = .zero
    @Published var aimPower: Float = 0.0
    var dragStart: SIMD3<Float>?

    // Position tracking for settlement detection
    private var lastStrikerPosition: SIMD3<Float>?
    private var lastCoinPositions: [UUID: SIMD3<Float>] = [:]
    private var settlementFrames: Int = 0
    private let settlementThreshold: Float = 0.0001  // Movement threshold
    private let requiredSettlementFrames: Int = 10  // Frames needed to confirm settlement

    // Physics checking
    var isPhysicsSettled: Bool {
        guard let striker = striker else { return true }

        // Check striker movement
        let currentStrikerPos = striker.position
        if let lastPos = lastStrikerPosition {
            let strikerMoved = simd_distance(currentStrikerPos, lastPos) > settlementThreshold
            if strikerMoved {
                settlementFrames = 0
                lastStrikerPosition = currentStrikerPos
                return false
            }
        }
        lastStrikerPosition = currentStrikerPos

        // Check coin movements
        for (id, coin) in coinEntities {
            let currentPos = coin.position
            if let lastPos = lastCoinPositions[id] {
                let moved = simd_distance(currentPos, lastPos) > settlementThreshold
                if moved {
                    settlementFrames = 0
                    lastCoinPositions[id] = currentPos
                    return false
                }
            }
            lastCoinPositions[id] = currentPos
        }

        settlementFrames += 1
        return settlementFrames >= requiredSettlementFrames
    }

    // MARK: - Scene Setup

    func setupScene(with gameManager: GameManager) {
        // Clear existing entities
        rootEntity.children.removeAll()
        coinEntities.removeAll()

        // Add lighting
        let lighting = CarromEntities.createLighting()
        rootEntity.addChild(lighting)

        // Create board
        let boardEntity = CarromEntities.createBoard()
        boardEntity.position = SIMD3<Float>(0, 0, 0)
        rootEntity.addChild(boardEntity)
        self.board = boardEntity

        // Create pockets
        pockets = CarromEntities.createPockets()
        for pocket in pockets {
            pocket.position.y = CarromEntities.boardThickness / 2 - CarromEntities.pocketDepth / 2
            rootEntity.addChild(pocket)
        }

        // Create coins based on game state
        setupCoins(from: gameManager)

        // Create striker
        let strikerEntity = CarromEntities.createStriker()
        strikerEntity.position = CarromEntities.strikerPosition(for: gameManager.currentPlayer)
        rootEntity.addChild(strikerEntity)
        self.striker = strikerEntity

        // Create aim line
        let aimLineEntity = CarromEntities.createAimLine()
        rootEntity.addChild(aimLineEntity)
        self.aimLine = aimLineEntity

        // Create power indicator
        let powerEntity = CarromEntities.createPowerIndicator()
        rootEntity.addChild(powerEntity)
        self.powerIndicator = powerEntity
    }

    private func setupCoins(from gameManager: GameManager) {
        let allPositions = CarromEntities.coinStartPositions()

        // Separate positions by color
        let whitePositions = allPositions.filter { $0.color == .white }.map { $0.position }
        let blackPositions = allPositions.filter { $0.color == .black }.map { $0.position }
        let queenPosition = allPositions.first { $0.color == .queen }?.position
            ?? SIMD3<Float>(0, CarromEntities.boardThickness / 2 + CarromEntities.coinHeight / 2 + 0.001, 0)

        var whiteIndex = 0
        var blackIndex = 0

        for coinData in gameManager.coins {
            guard !coinData.isPocketed else { continue }

            let position: SIMD3<Float>
            switch coinData.color {
            case .queen:
                position = queenPosition
            case .white:
                if whiteIndex < whitePositions.count {
                    position = whitePositions[whiteIndex]
                    whiteIndex += 1
                } else {
                    // Fallback position
                    let y = CarromEntities.boardThickness / 2 + CarromEntities.coinHeight / 2 + 0.001
                    position = SIMD3<Float>(Float(whiteIndex - whitePositions.count) * 0.035, y, 0.02)
                    whiteIndex += 1
                }
            case .black:
                if blackIndex < blackPositions.count {
                    position = blackPositions[blackIndex]
                    blackIndex += 1
                } else {
                    // Fallback position
                    let y = CarromEntities.boardThickness / 2 + CarromEntities.coinHeight / 2 + 0.001
                    position = SIMD3<Float>(Float(blackIndex - blackPositions.count) * 0.035, y, -0.02)
                    blackIndex += 1
                }
            }

            let coinEntity = CarromEntities.createCoin(id: coinData.id, color: coinData.color)
            coinEntity.position = position
            rootEntity.addChild(coinEntity)
            coinEntities[coinData.id] = coinEntity
        }
    }

    // MARK: - Striker Control

    func resetStrikerPosition(for player: Player) {
        guard let striker = striker else { return }

        striker.position = CarromEntities.strikerPosition(for: player)

        // Reset physics
        if var physics = striker.components[PhysicsBodyComponent.self] {
            physics.mode = .dynamic
            striker.components.set(physics)
        }
    }

    func moveStrikerAlongBaseline(xOffset: Float, for player: Player) {
        guard let striker = striker else { return }

        let basePosition = CarromEntities.strikerPosition(for: player)
        let maxOffset = CarromEntities.boardSize / 2 - CarromEntities.pocketRadius - CarromEntities.strikerRadius - 0.01

        let clampedX = max(-maxOffset, min(maxOffset, xOffset))
        striker.position = SIMD3<Float>(clampedX, basePosition.y, basePosition.z)
    }

    // MARK: - Aiming

    func startAiming(at position: SIMD3<Float>) {
        guard let striker = striker else { return }

        isAiming = true
        dragStart = striker.position
        aimLine?.isEnabled = true
        powerIndicator?.isEnabled = true
    }

    func updateAim(to position: SIMD3<Float>) {
        guard isAiming, let striker = striker, let start = dragStart else { return }

        // Calculate aim direction (opposite of drag)
        let dragVector = SIMD3<Float>(position.x - start.x, 0, position.z - start.z)
        let dragLength = length(dragVector)

        if dragLength > 0.001 {
            aimDirection = -normalize(dragVector)
            aimPower = min(dragLength / 0.05, 1.0)  // Max 5cm drag = 100% power

            // Update aim line
            updateAimLine()
            updatePowerIndicator()
        }
    }

    private func updateAimLine() {
        guard let aimLine = aimLine, let striker = striker else { return }

        let lineLength: Float = 0.1 * (0.3 + aimPower * 0.7)  // Scale with power

        aimLine.position = striker.position + aimDirection * (lineLength / 2)
        aimLine.position.y = striker.position.y + 0.002

        // Rotate to face aim direction
        let angle = atan2(aimDirection.x, aimDirection.z)
        aimLine.orientation = simd_quatf(angle: angle, axis: SIMD3<Float>(0, 1, 0))

        // Scale length
        aimLine.scale = SIMD3<Float>(1, 1, lineLength / 0.1)
        aimLine.isEnabled = true
    }

    private func updatePowerIndicator() {
        guard let powerIndicator = powerIndicator, let striker = striker else { return }

        powerIndicator.position = striker.position + SIMD3<Float>(0.03, 0.01, 0)
        powerIndicator.scale = SIMD3<Float>(1, 1, aimPower)

        // Color based on power
        var material = UnlitMaterial()
        let color: UIColor
        if aimPower < 0.3 {
            color = .green
        } else if aimPower < 0.7 {
            color = .yellow
        } else {
            color = .red
        }
        material.color = .init(tint: color.withAlphaComponent(0.8))
        powerIndicator.model?.materials = [material]
    }

    func cancelAiming() {
        isAiming = false
        dragStart = nil
        aimLine?.isEnabled = false
        powerIndicator?.isEnabled = false
    }

    // MARK: - Shooting

    func shoot() -> Bool {
        guard isAiming, let striker = striker, aimPower > 0.05 else {
            cancelAiming()
            return false
        }

        // Calculate impulse
        let impulseMagnitude = aimPower * 0.08  // Scaled for good gameplay feel
        let impulse = aimDirection * impulseMagnitude

        // Apply impulse to striker
        if var physics = striker.components[PhysicsBodyComponent.self] {
            striker.components.set(physics)
        }

        // Use RealityKit's physics system to apply force
        // Since direct impulse application varies by RealityKit version,
        // we'll set the velocity directly via transform animation
        applyImpulseToStriker(impulse)

        // Clean up aiming state
        isAiming = false
        dragStart = nil
        aimLine?.isEnabled = false
        powerIndicator?.isEnabled = false

        return true
    }

    private func applyImpulseToStriker(_ impulse: SIMD3<Float>) {
        guard let striker = striker else { return }

        // For physics-based movement, we'll use addForce or velocity
        // This is a simplified version - in actual RealityKit, you'd use
        // PhysicsBodyComponent with proper impulse application
        striker.addForce(impulse * 100, relativeTo: nil)
    }

    // MARK: - Pocket Detection

    func checkPockets() -> [UUID] {
        var pocketedCoinIds: [UUID] = []

        for (coinId, coinEntity) in coinEntities {
            // Check if coin is near any pocket
            for pocket in pockets {
                let distance = simd_distance(
                    SIMD2<Float>(coinEntity.position.x, coinEntity.position.z),
                    SIMD2<Float>(pocket.position.x, pocket.position.z)
                )

                if distance < CarromEntities.pocketRadius {
                    pocketedCoinIds.append(coinId)
                    coinEntity.isEnabled = false
                    break
                }
            }
        }

        return pocketedCoinIds
    }

    func checkStrikerPocketed() -> Bool {
        guard let striker = striker else { return false }

        for pocket in pockets {
            let distance = simd_distance(
                SIMD2<Float>(striker.position.x, striker.position.z),
                SIMD2<Float>(pocket.position.x, pocket.position.z)
            )

            if distance < CarromEntities.pocketRadius {
                return true
            }
        }

        return false
    }

    // MARK: - Physics Settlement Check

    func waitForPhysicsSettlement(completion: @escaping @MainActor () -> Void) {
        // Check periodically until all entities have settled
        var checkCount = 0
        let maxChecks = 100  // 5 seconds max at 20Hz

        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            checkCount += 1

            if checkCount >= maxChecks {
                timer.invalidate()
                Task { @MainActor in
                    completion()
                }
                return
            }

            // Position-based settlement check
            Task { @MainActor [weak self] in
                if self?.areEntitiesSettled() == true {
                    timer.invalidate()
                    completion()
                }
            }
        }
    }

    private func areEntitiesSettled() -> Bool {
        return isPhysicsSettled
    }

    func resetSettlementTracking() {
        lastStrikerPosition = nil
        lastCoinPositions.removeAll()
        settlementFrames = 0
    }

    // MARK: - Coin Return

    func returnCoin(id: UUID, color: CoinColor) {
        guard let coinEntity = coinEntities[id] else { return }

        // Return to center
        let y = CarromEntities.boardThickness / 2 + CarromEntities.coinHeight / 2 + 0.001
        coinEntity.position = SIMD3<Float>(0, y, 0)
        coinEntity.isEnabled = true
    }

    // MARK: - Cleanup

    func removeCoin(id: UUID) {
        coinEntities[id]?.removeFromParent()
        coinEntities.removeValue(forKey: id)
    }
}
