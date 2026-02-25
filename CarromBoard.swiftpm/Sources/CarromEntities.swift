import RealityKit
import UIKit

/// Factory for creating all Carrom game entities
enum CarromEntities {

    // MARK: - Constants

    /// Board dimensions (30cm x 30cm in design, scaled for RealityKit)
    static let boardSize: Float = 0.3  // 30cm
    static let boardThickness: Float = 0.01  // 1cm
    static let boardColor = UIColor(red: 0.173, green: 0.094, blue: 0.063, alpha: 1.0)  // #2C1810
    static let boardHighlight = UIColor(red: 0.227, green: 0.141, blue: 0.078, alpha: 1.0)  // #3A2414

    /// Pocket dimensions
    static let pocketRadius: Float = 0.025  // 2.5cm
    static let pocketDepth: Float = 0.01  // 1cm
    static let pocketOffset: Float = 0.125  // Distance from center to pocket

    /// Coin dimensions
    static let coinRadius: Float = 0.015  // 1.5cm
    static let coinHeight: Float = 0.005  // 0.5cm (slightly thicker for visibility)

    /// Striker dimensions (slightly larger than coins)
    static let strikerRadius: Float = 0.018  // 1.8cm
    static let strikerHeight: Float = 0.006  // 0.6cm

    /// Colors
    static let whiteColor = UIColor(red: 0.96, green: 0.96, blue: 0.96, alpha: 1.0)  // #F5F5F5
    static let blackColor = UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 1.0)  // #1A1A1A
    static let queenColor = UIColor(red: 0.769, green: 0.118, blue: 0.227, alpha: 1.0)  // #C41E3A
    static let strikerColor = UIColor(red: 1.0, green: 1.0, blue: 0.94, alpha: 1.0)  // Ivory

    /// Physics properties
    static let coinMass: Float = 0.01  // 10g
    static let coinFriction: Float = 0.3
    static let coinRestitution: Float = 0.6
    static let strikerMass: Float = 0.015  // 15g

    // MARK: - Board Creation

    /// Creates the main carrom board entity
    static func createBoard() -> ModelEntity {
        // Create walnut wood textured board
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: boardColor)
        material.roughness = .init(floatLiteral: 0.7)
        material.metallic = .init(floatLiteral: 0.0)

        let boardMesh = MeshResource.generateBox(
            width: boardSize,
            height: boardThickness,
            depth: boardSize,
            cornerRadius: 0.005
        )

        let board = ModelEntity(mesh: boardMesh, materials: [material])
        board.name = "board"

        // Add physics body (static/kinematic)
        let boardShape = ShapeResource.generateBox(
            width: boardSize,
            height: boardThickness,
            depth: boardSize
        )
        board.components.set(CollisionComponent(shapes: [boardShape]))
        board.components.set(PhysicsBodyComponent(
            shapes: [boardShape],
            mass: 0,
            mode: .static
        ))

        // Create the playing surface (slightly raised)
        let surfaceMaterial = createPlayingSurfaceMaterial()
        let surfaceMesh = MeshResource.generateBox(
            width: boardSize - 0.02,
            height: 0.001,
            depth: boardSize - 0.02,
            cornerRadius: 0.002
        )
        let surface = ModelEntity(mesh: surfaceMesh, materials: [surfaceMaterial])
        surface.position = SIMD3<Float>(0, boardThickness / 2 + 0.0005, 0)
        surface.name = "playingSurface"
        board.addChild(surface)

        // Add border lines
        addBorderLines(to: board)

        return board
    }

    private static func createPlayingSurfaceMaterial() -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        // Slightly lighter walnut for playing surface
        material.baseColor = .init(tint: UIColor(red: 0.25, green: 0.15, blue: 0.1, alpha: 1.0))
        material.roughness = .init(floatLiteral: 0.4)  // Smooth playing surface
        material.metallic = .init(floatLiteral: 0.0)
        return material
    }

    private static func addBorderLines(to board: ModelEntity) {
        // Create center circle
        let centerCircle = createCircleLine(radius: 0.03, color: .white)
        centerCircle.position = SIMD3<Float>(0, boardThickness / 2 + 0.002, 0)
        board.addChild(centerCircle)

        // Create outer circles at corners (around pockets)
        let cornerPositions: [SIMD3<Float>] = [
            SIMD3<Float>(-pocketOffset, boardThickness / 2 + 0.002, -pocketOffset),
            SIMD3<Float>(pocketOffset, boardThickness / 2 + 0.002, -pocketOffset),
            SIMD3<Float>(-pocketOffset, boardThickness / 2 + 0.002, pocketOffset),
            SIMD3<Float>(pocketOffset, boardThickness / 2 + 0.002, pocketOffset)
        ]

        for pos in cornerPositions {
            let circle = createCircleLine(radius: pocketRadius + 0.005, color: .white)
            circle.position = pos
            board.addChild(circle)
        }

        // Add baseline for striker
        addBaselines(to: board)
    }

    private static func createCircleLine(radius: Float, color: UIColor) -> ModelEntity {
        var material = UnlitMaterial()
        material.color = .init(tint: color.withAlphaComponent(0.5))

        // Create thin torus for circle line
        let torusMesh = MeshResource.generateBox(width: radius * 2, height: 0.001, depth: 0.002)
        let circle = ModelEntity(mesh: torusMesh, materials: [material])

        return circle
    }

    private static func addBaselines(to board: ModelEntity) {
        var material = UnlitMaterial()
        material.color = .init(tint: .white.withAlphaComponent(0.4))

        // Player 1 baseline (bottom)
        let line1Mesh = MeshResource.generateBox(width: boardSize - 0.04, height: 0.001, depth: 0.002)
        let baseline1 = ModelEntity(mesh: line1Mesh, materials: [material])
        baseline1.position = SIMD3<Float>(0, boardThickness / 2 + 0.002, 0.08)
        baseline1.name = "baseline1"
        board.addChild(baseline1)

        // Player 2 baseline (top)
        let baseline2 = ModelEntity(mesh: line1Mesh, materials: [material])
        baseline2.position = SIMD3<Float>(0, boardThickness / 2 + 0.002, -0.08)
        baseline2.name = "baseline2"
        board.addChild(baseline2)
    }

    // MARK: - Pocket Creation

    /// Creates the four corner pockets
    static func createPockets() -> [ModelEntity] {
        var pockets: [ModelEntity] = []

        let positions: [SIMD3<Float>] = [
            SIMD3<Float>(-pocketOffset, 0, -pocketOffset),  // Top-left
            SIMD3<Float>(pocketOffset, 0, -pocketOffset),   // Top-right
            SIMD3<Float>(-pocketOffset, 0, pocketOffset),   // Bottom-left
            SIMD3<Float>(pocketOffset, 0, pocketOffset)     // Bottom-right
        ]

        for (index, position) in positions.enumerated() {
            let pocket = createPocket(at: position, index: index)
            pockets.append(pocket)
        }

        return pockets
    }

    private static func createPocket(at position: SIMD3<Float>, index: Int) -> ModelEntity {
        // Create black velvet interior
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(red: 0.05, green: 0.05, blue: 0.05, alpha: 1.0))
        material.roughness = .init(floatLiteral: 0.9)

        let pocketMesh = MeshResource.generateCylinder(height: pocketDepth, radius: pocketRadius)
        let pocket = ModelEntity(mesh: pocketMesh, materials: [material])
        pocket.position = position
        pocket.name = "pocket_\(index)"

        // Add collision for detection (trigger, not physical)
        let pocketShape = ShapeResource.generateCylinder(height: pocketDepth * 2, radius: pocketRadius)
        var collision = CollisionComponent(shapes: [pocketShape])
        collision.mode = .trigger
        pocket.components.set(collision)

        return pocket
    }

    // MARK: - Coin Creation

    /// Creates a coin entity with specified color
    static func createCoin(id: UUID, color: CoinColor) -> ModelEntity {
        let uiColor: UIColor
        switch color {
        case .white: uiColor = whiteColor
        case .black: uiColor = blackColor
        case .queen: uiColor = queenColor
        }

        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: uiColor)
        material.roughness = .init(floatLiteral: 0.2)  // Glossy
        material.metallic = .init(floatLiteral: 0.3)   // Slight metallic sheen

        // Add emission for queen to make it stand out
        if color == .queen {
            material.emissiveColor = .init(color: .init(tint: queenColor.withAlphaComponent(0.3)))
            material.emissiveIntensity = 0.2
        }

        let coinMesh = MeshResource.generateCylinder(height: coinHeight, radius: coinRadius)
        let coin = ModelEntity(mesh: coinMesh, materials: [material])
        coin.name = "coin_\(id.uuidString)_\(color.rawValue)"

        // Add physics
        let coinShape = ShapeResource.generateCylinder(height: coinHeight, radius: coinRadius)
        coin.components.set(CollisionComponent(shapes: [coinShape]))

        var physicsBody = PhysicsBodyComponent(
            shapes: [coinShape],
            mass: coinMass,
            mode: .dynamic
        )
        physicsBody.linearDamping = 0.5  // Simulate board friction
        physicsBody.angularDamping = 0.5
        coin.components.set(physicsBody)

        return coin
    }

    /// Returns initial coin positions in pyramid formation
    static func coinStartPositions() -> [(position: SIMD3<Float>, color: CoinColor)] {
        var positions: [(position: SIMD3<Float>, color: CoinColor)] = []

        let y: Float = boardThickness / 2 + coinHeight / 2 + 0.001

        // Queen at center
        positions.append((SIMD3<Float>(0, y, 0), .queen))

        // Inner ring (alternating white and black)
        let innerRadius: Float = coinRadius * 2.2
        for i in 0..<6 {
            let angle = Float(i) * .pi / 3.0
            let x = cos(angle) * innerRadius
            let z = sin(angle) * innerRadius
            let color: CoinColor = (i % 2 == 0) ? .white : .black
            positions.append((SIMD3<Float>(x, y, z), color))
        }

        // Outer ring (alternating)
        let outerRadius: Float = coinRadius * 4.2
        for i in 0..<12 {
            let angle = Float(i) * .pi / 6.0 + .pi / 12.0
            let x = cos(angle) * outerRadius
            let z = sin(angle) * outerRadius
            let color: CoinColor = (i % 2 == 0) ? .white : .black
            positions.append((SIMD3<Float>(x, y, z), color))
        }

        return positions
    }

    // MARK: - Striker Creation

    /// Creates the striker entity
    static func createStriker() -> ModelEntity {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: strikerColor)
        material.roughness = .init(floatLiteral: 0.15)  // Very glossy
        material.metallic = .init(floatLiteral: 0.4)

        let strikerMesh = MeshResource.generateCylinder(height: strikerHeight, radius: strikerRadius)
        let striker = ModelEntity(mesh: strikerMesh, materials: [material])
        striker.name = "striker"

        // Add physics
        let strikerShape = ShapeResource.generateCylinder(height: strikerHeight, radius: strikerRadius)
        striker.components.set(CollisionComponent(shapes: [strikerShape]))

        var physicsBody = PhysicsBodyComponent(
            shapes: [strikerShape],
            mass: strikerMass,
            mode: .dynamic
        )
        physicsBody.linearDamping = 0.4
        physicsBody.angularDamping = 0.4
        striker.components.set(physicsBody)

        return striker
    }

    /// Returns striker starting position for given player
    static func strikerPosition(for player: Player) -> SIMD3<Float> {
        let y: Float = boardThickness / 2 + strikerHeight / 2 + 0.001
        let z: Float = player == .player1 ? 0.08 : -0.08
        return SIMD3<Float>(0, y, z)
    }

    // MARK: - Aim Line Creation

    /// Creates the aim line indicator
    static func createAimLine() -> ModelEntity {
        var material = UnlitMaterial()
        material.color = .init(tint: UIColor.red.withAlphaComponent(0.7))

        let lineMesh = MeshResource.generateBox(width: 0.002, height: 0.001, depth: 0.1)
        let aimLine = ModelEntity(mesh: lineMesh, materials: [material])
        aimLine.name = "aimLine"
        aimLine.isEnabled = false

        return aimLine
    }

    // MARK: - Power Indicator

    /// Creates a power indicator bar
    static func createPowerIndicator() -> ModelEntity {
        var material = UnlitMaterial()
        material.color = .init(tint: UIColor.green.withAlphaComponent(0.8))

        let barMesh = MeshResource.generateBox(width: 0.005, height: 0.002, depth: 0.05)
        let powerBar = ModelEntity(mesh: barMesh, materials: [material])
        powerBar.name = "powerIndicator"
        powerBar.isEnabled = false

        return powerBar
    }

    // MARK: - Lighting

    /// Creates the scene lighting
    static func createLighting() -> Entity {
        let lightAnchor = Entity()
        lightAnchor.name = "lighting"

        // Key light (main light from 45 degrees)
        let keyLight = DirectionalLight()
        keyLight.light.color = .white
        keyLight.light.intensity = 1500
        keyLight.light.isRealWorldProxy = false
        keyLight.shadow = DirectionalLightComponent.Shadow(
            maximumDistance: 1.0,
            depthBias: 0.01
        )
        keyLight.look(at: SIMD3<Float>(0, 0, 0), from: SIMD3<Float>(0.5, 0.5, 0.5), relativeTo: nil)
        lightAnchor.addChild(keyLight)

        // Ambient fill
        let ambientLight = DirectionalLight()
        ambientLight.light.color = .white
        ambientLight.light.intensity = 300
        ambientLight.look(at: SIMD3<Float>(0, 0, 0), from: SIMD3<Float>(-0.3, 0.4, -0.3), relativeTo: nil)
        lightAnchor.addChild(ambientLight)

        return lightAnchor
    }
}

// MARK: - Helper Extensions

extension Entity {
    /// Apply a linear force to an entity with physics
    func addForce(_ force: SIMD3<Float>, relativeTo referenceEntity: Entity?) {
        // In RealityKit, we manipulate physics through the scene's physics simulation
        // This is handled by the physics engine automatically
        // For manual impulse, we'd need to use PhysicsMotionComponent or similar
        guard var motion = self.components[PhysicsMotionComponent.self] else {
            // Create motion component if it doesn't exist
            var motionComponent = PhysicsMotionComponent()
            motionComponent.linearVelocity = force
            self.components.set(motionComponent)
            return
        }
        motion.linearVelocity += force
        self.components.set(motion)
    }
}
