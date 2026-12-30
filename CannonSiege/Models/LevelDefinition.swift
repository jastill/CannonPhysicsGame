import Foundation
import simd

/// Specification of a single rigid building block in a castle or fort.
struct BlockSpec: Identifiable, Sendable {
    let id: String
    let label: String
    let material: BlockMaterial
    /// Center position in world coordinates (meters). Castle sits around z = -34m, ground at y = 0.
    let position: SIMD3<Double>
    /// Full extents (width X, height Y, depth Z) in meters.
    let size: SIMD3<Double>
    /// Optional Y-axis rotation in radians.
    let rotationY: Double
    /// If true, block is a fixed immovable anchor (e.g. embedded bedrock plinth or fixed gantry beam).
    let isStaticAnchor: Bool
    /// If true, block is suspended by one or more physics chains.
    let isChained: Bool

    init(
        id: String,
        label: String,
        material: BlockMaterial,
        position: SIMD3<Double>,
        size: SIMD3<Double>,
        rotationY: Double = 0,
        isStaticAnchor: Bool = false,
        isChained: Bool = false
    ) {
        self.id = id
        self.label = label
        self.material = material
        self.position = position
        self.size = size
        self.rotationY = rotationY
        self.isStaticAnchor = isStaticAnchor
        self.isChained = isChained
    }

    var volumeM3: Double { (size.x * size.y * size.z) / PhysicsConstants.blockVolumeScale }
    var massKg: Double { volumeM3 * material.densityKgPerM3 }
}

/// Specification of a real multi-link physics chain suspending a block from an overhead point or block.
struct ChainSpec: Identifiable, Sendable {
    let id: String
    /// ID of the top supporting block (or nil to anchor to a fixed world coordinate).
    let topBlockID: String?
    /// Local anchor offset on top block (or world coordinate if `topBlockID == nil`).
    let topAnchor: SIMD3<Double>
    /// ID of the suspended block hanging from the bottom of the chain.
    let bottomBlockID: String
    /// Local anchor offset on the bottom block (relative to its center).
    let bottomAnchorLocal: SIMD3<Double>
    /// Number of discrete articulated chain links.
    let linkCount: Int
}

/// A playable castle / fort level with architectural blocks, chains, and an educational prompt.
struct LevelDefinition: Identifiable, Sendable {
    let id: Int
    let name: String
    let subtitle: String
    let difficulty: String
    let engineeringConcept: String
    let engineeringTip: String
    let defaultWindMS: SIMD3<Double>
    let blocks: [BlockSpec]
    let chains: [ChainSpec]

    /// All 5 hand-crafted fortresses & castles scaling progressively from compact outpost to massive citadel.
    static let allLevels: [LevelDefinition] = [
        makeWatchtowerOutpost(),
        makeChainBridgeGatehouse(),
        makeSwingingPendulumFort(),
        makeTwinTowerCitadel(),
        makeGrandSiegeFortress()
    ]
}

// MARK: - Castle & Fort Generators
private extension LevelDefinition {
    static let castleZ: Double = -34.0

    /// Creates a clean vertical stack of blocks with zero interpenetration.
    static func pillar(
        prefix: String,
        label: String,
        material: BlockMaterial,
        x: Double,
        z: Double,
        baseY: Double = 0.0,
        blockWidth: Double,
        blockHeight: Double,
        blockDepth: Double,
        count: Int
    ) -> [BlockSpec] {
        var result: [BlockSpec] = []
        for i in 0..<count {
            let y = baseY + (Double(i) + 0.5) * blockHeight
            result.append(BlockSpec(
                id: "\(prefix)_\(i)",
                label: "\(label) Tier \(i + 1)",
                material: material,
                position: SIMD3<Double>(x, y, z),
                size: SIMD3<Double>(blockWidth, blockHeight, blockDepth)
            ))
        }
        return result
    }

    // MARK: Level 1 - Stone Watchtower Outpost (Compact Starter: 27 blocks, 1 chain)
    static func makeWatchtowerOutpost() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Left and right main granite base columns (3 tiers each -> y = 0..4.8)
        blocks += pillar(prefix: "LCol", label: "West Pier", material: .granite, x: -2.4, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 1.8, count: 3)
        blocks += pillar(prefix: "RCol", label: "East Pier", material: .granite, x: 2.4, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 1.8, count: 3)

        // Back buttress column for 3D depth
        blocks += pillar(prefix: "BCol", label: "Rear Buttress", material: .limestone, x: 0.0, z: z - 2.2, blockWidth: 2.0, blockHeight: 1.6, blockDepth: 1.4, count: 3)

        // Central oak timber lintel spanning the two piers (y = 4.8..5.7)
        blocks.append(BlockSpec(
            id: "MainLintel",
            label: "Oak Main Lintel",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 5.25, z),
            size: SIMD3<Double>(6.8, 0.9, 1.7)
        ))

        // Upper watchtower walls (y = 5.7..8.5)
        blocks += pillar(prefix: "UL", label: "Upper West Wall", material: .limestone, x: -2.0, z: z, baseY: 5.7, blockWidth: 1.3, blockHeight: 1.4, blockDepth: 1.5, count: 2)
        blocks += pillar(prefix: "UR", label: "Upper East Wall", material: .limestone, x: 2.0, z: z, baseY: 5.7, blockWidth: 1.3, blockHeight: 1.4, blockDepth: 1.5, count: 2)

        // Roof cap beam (y = 8.5..9.3)
        blocks.append(BlockSpec(
            id: "RoofCap",
            label: "Crown Parapet Beam",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 8.9, z),
            size: SIMD3<Double>(6.2, 0.8, 1.7)
        ))

        // Crenelations (merlons) on top (y = 9.3..10.3)
        for (idx, mx) in [-2.3, 0.0, 2.3].enumerated() {
            blocks.append(BlockSpec(
                id: "Merlon_\(idx)",
                label: "Battlement Merlon",
                material: .limestone,
                position: SIMD3<Double>(mx, 9.8, z),
                size: SIMD3<Double>(1.0, 1.0, 1.2)
            ))
        }

        // Dynamic two-post oak timber hoist frame holding a swinging chained counterweight
        blocks += pillar(prefix: "HoistPostL", label: "West Hoist Timber", material: .oakTimber, x: 4.3, z: z, blockWidth: 0.95, blockHeight: 4.2, blockDepth: 1.05, count: 2)
        blocks += pillar(prefix: "HoistPostR", label: "East Hoist Timber", material: .oakTimber, x: 8.3, z: z, blockWidth: 0.95, blockHeight: 4.2, blockDepth: 1.05, count: 2)

        blocks.append(BlockSpec(
            id: "CraneArm",
            label: "Watchtower Hoist Beam",
            material: .oakTimber,
            position: SIMD3<Double>(6.3, 8.75, z),
            size: SIMD3<Double>(5.2, 0.7, 1.05)
        ))

        blocks.append(BlockSpec(
            id: "HangingWeight",
            label: "Chained Counterweight",
            material: .castIron,
            position: SIMD3<Double>(6.3, 4.2, z),
            size: SIMD3<Double>(1.05, 1.05, 1.05),
            isChained: true
        ))

        chains.append(ChainSpec(
            id: "HoistChain",
            topBlockID: "CraneArm",
            topAnchor: SIMD3<Double>(0.0, -0.36, 0.0),
            bottomBlockID: "HangingWeight",
            bottomAnchorLocal: SIMD3<Double>(0.0, 0.55, 0.0),
            linkCount: 7
        ))

        // Courtyard two-tier brick wall in front
        for i in 0..<3 {
            let x = -2.2 + Double(i) * 2.2
            blocks.append(BlockSpec(
                id: "FrontWallBot_\(i)",
                label: "Outer Brick Base",
                material: .brick,
                position: SIMD3<Double>(x, 0.55, z + 3.4),
                size: SIMD3<Double>(1.85, 1.1, 0.9)
            ))
            blocks.append(BlockSpec(
                id: "FrontWallTop_\(i)",
                label: "Outer Brick Coping",
                material: .brick,
                position: SIMD3<Double>(x, 1.65, z + 3.4),
                size: SIMD3<Double>(1.75, 1.1, 0.9)
            ))
        }

        return LevelDefinition(
            id: 1,
            name: "Stone Watchtower",
            subtitle: "Compact outpost with oak lintel & chained timber hoist",
            difficulty: "Beginner",
            engineeringConcept: "Overburden Stress & Friction",
            engineeringTip: "Switch to Stress (σ) view to see how the bottom granite piers carry the tower's weight. Hit the oak lintel 2–3 times to snap it in half, or topple the timber hoist!",
            defaultWindMS: SIMD3<Double>(0, 0, 0),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 2 - Chain-Bridge Gatehouse (Medium Fortress: 59 blocks, 2 chains)
    static func makeChainBridgeGatehouse() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Front Defensive Brick Barbican Wings (z + 4.4)
        for (idx, bx) in [-5.4, -3.2, 3.2, 5.4].enumerated() {
            blocks += pillar(prefix: "Barb_\(idx)", label: "Barbican Brick", material: .brick, x: bx, z: z + 4.4, blockWidth: 1.8, blockHeight: 1.1, blockDepth: 0.95, count: 2)
        }
        blocks.append(BlockSpec(id: "BarbLintelW", label: "West Barbican Beam", material: .oakTimber, position: SIMD3<Double>(-4.3, 2.5, z + 4.4), size: SIMD3<Double>(4.2, 0.6, 1.05)))
        blocks.append(BlockSpec(id: "BarbLintelE", label: "East Barbican Beam", material: .oakTimber, position: SIMD3<Double>(4.3, 2.5, z + 4.4), size: SIMD3<Double>(4.2, 0.6, 1.05)))

        // Tall 4-Story West Gate Tower + Upper Turret (x = -6.8 .. -4.0)
        blocks += pillar(prefix: "WTL", label: "West Tower Outer", material: .granite, x: -6.8, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 2.0, count: 4)
        blocks += pillar(prefix: "WTR", label: "West Tower Inner", material: .granite, x: -4.0, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 2.0, count: 4)
        blocks.append(BlockSpec(id: "WTCap", label: "West Turret Deck", material: .reinforcedStone, position: SIMD3<Double>(-5.4, 6.8, z), size: SIMD3<Double>(4.8, 0.8, 2.2)))
        blocks += pillar(prefix: "WTUL", label: "West Turret Wall", material: .limestone, x: -6.7, z: z, baseY: 7.2, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.6, count: 2)
        blocks += pillar(prefix: "WTUR", label: "West Turret Wall", material: .limestone, x: -4.1, z: z, baseY: 7.2, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.6, count: 2)
        blocks.append(BlockSpec(id: "WTRoof", label: "West Turret Roof", material: .reinforcedStone, position: SIMD3<Double>(-5.4, 10.15, z), size: SIMD3<Double>(4.2, 0.7, 1.8)))
        blocks.append(BlockSpec(id: "WTM1", label: "West Merlon", material: .limestone, position: SIMD3<Double>(-6.7, 10.95, z), size: SIMD3<Double>(0.9, 0.9, 1.2)))
        blocks.append(BlockSpec(id: "WTM2", label: "West Merlon", material: .limestone, position: SIMD3<Double>(-4.1, 10.95, z), size: SIMD3<Double>(0.9, 0.9, 1.2)))

        // Tall 4-Story East Gate Tower + Upper Turret (x = +4.0 .. +6.8)
        blocks += pillar(prefix: "ETL", label: "East Tower Inner", material: .granite, x: 4.0, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 2.0, count: 4)
        blocks += pillar(prefix: "ETR", label: "East Tower Outer", material: .granite, x: 6.8, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 2.0, count: 4)
        blocks.append(BlockSpec(id: "ETCap", label: "East Turret Deck", material: .reinforcedStone, position: SIMD3<Double>(5.4, 6.8, z), size: SIMD3<Double>(4.8, 0.8, 2.2)))
        blocks += pillar(prefix: "ETUL", label: "East Turret Wall", material: .limestone, x: 4.1, z: z, baseY: 7.2, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.6, count: 2)
        blocks += pillar(prefix: "ETUR", label: "East Turret Wall", material: .limestone, x: 6.7, z: z, baseY: 7.2, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.6, count: 2)
        blocks.append(BlockSpec(id: "ETRoof", label: "East Turret Roof", material: .reinforcedStone, position: SIMD3<Double>(5.4, 10.15, z), size: SIMD3<Double>(4.2, 0.7, 1.8)))
        blocks.append(BlockSpec(id: "ETM1", label: "East Merlon", material: .limestone, position: SIMD3<Double>(4.1, 10.95, z), size: SIMD3<Double>(0.9, 0.9, 1.2)))
        blocks.append(BlockSpec(id: "ETM2", label: "East Merlon", material: .limestone, position: SIMD3<Double>(6.7, 10.95, z), size: SIMD3<Double>(0.9, 0.9, 1.2)))

        // Gatehouse Arch Beam spanning between WTCap (-3.0) and ETCap (+3.0), clear of upper walls (±3.55)
        blocks.append(BlockSpec(
            id: "GateArch",
            label: "Gatehouse Arch Beam",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 7.6, z),
            size: SIMD3<Double>(6.9, 0.8, 1.8)
        ))
        for (idx, mx) in [-2.2, 0.0, 2.2].enumerated() {
            blocks.append(BlockSpec(
                id: "ArchMerlon_\(idx)",
                label: "Archway Battlement",
                material: .limestone,
                position: SIMD3<Double>(mx, 8.45, z),
                size: SIMD3<Double>(0.9, 0.9, 1.2)
            ))
        }

        // Hanging Portcullis slab suspended on TWO chains from the Gatehouse Arch
        blocks.append(BlockSpec(
            id: "HangingGate",
            label: "Chained Portcullis Slab",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 3.5, z),
            size: SIMD3<Double>(4.6, 2.2, 0.85),
            isChained: true
        ))
        chains.append(ChainSpec(
            id: "GateChainL",
            topBlockID: "GateArch",
            topAnchor: SIMD3<Double>(-1.7, -0.42, 0.0),
            bottomBlockID: "HangingGate",
            bottomAnchorLocal: SIMD3<Double>(-1.7, 1.12, 0.0),
            linkCount: 6
        ))
        chains.append(ChainSpec(
            id: "GateChainR",
            topBlockID: "GateArch",
            topAnchor: SIMD3<Double>(1.7, -0.42, 0.0),
            bottomBlockID: "HangingGate",
            bottomAnchorLocal: SIMD3<Double>(1.7, 1.12, 0.0),
            linkCount: 6
        ))

        // Inner Guardhouse behind the gate (z - 4.4)
        for (idx, kx) in [-2.8, 0.0, 2.8].enumerated() {
            blocks += pillar(prefix: "KeepP_\(idx)", label: "Inner Keep Pier", material: .brick, x: kx, z: z - 4.4, blockWidth: 1.3, blockHeight: 1.5, blockDepth: 1.5, count: 3)
        }
        blocks.append(BlockSpec(id: "KeepBeamW", label: "Inner Keep Oak Beam", material: .oakTimber, position: SIMD3<Double>(-1.5, 4.85, z - 4.4), size: SIMD3<Double>(2.85, 0.7, 1.6)))
        blocks.append(BlockSpec(id: "KeepBeamE", label: "Inner Keep Oak Beam", material: .oakTimber, position: SIMD3<Double>(1.5, 4.85, z - 4.4), size: SIMD3<Double>(2.85, 0.7, 1.6)))
        blocks.append(BlockSpec(id: "KeepRoof", label: "Inner Keep Crown", material: .limestone, position: SIMD3<Double>(0.0, 5.9, z - 4.4), size: SIMD3<Double>(4.6, 1.4, 1.5)))

        return LevelDefinition(
            id: 2,
            name: "Chain-Bridge Gatehouse",
            subtitle: "Barbican walls, twin fortified turrets & rocking portcullis",
            difficulty: "Intermediate",
            engineeringConcept: "Dual-Chain Tension & Rocking Dynamics",
            engineeringTip: "Strike one corner of the chained portcullis to create asymmetric chain tension and torsional rocking — or smash through the barbican and topple a gate tower!",
            defaultWindMS: SIMD3<Double>(2.5, 0, 0),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 3 - Swinging Pendulum Fortress (Large: 73 blocks, 3 chains)
    static func makeSwingingPendulumFort() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Front Heavy Overhead Gantry + 5-Story Corner Bastions + Outer Brick Flanks (z + 3.2)
        blocks.append(BlockSpec(
            id: "GantryTop",
            label: "Fortress Gantry Crossbeam",
            material: .castIron,
            position: SIMD3<Double>(0.0, 9.9, z + 3.2),
            size: SIMD3<Double>(16.2, 0.8, 1.3),
            isStaticAnchor: true
        ))
        blocks += pillar(prefix: "GLeft", label: "West Gantry Bastion", material: .granite, x: -7.2, z: z + 3.2, blockWidth: 1.8, blockHeight: 1.9, blockDepth: 2.0, count: 5)
        blocks += pillar(prefix: "GRight", label: "East Gantry Bastion", material: .granite, x: 7.2, z: z + 3.2, blockWidth: 1.8, blockHeight: 1.9, blockDepth: 2.0, count: 5)

        // Outer flank brick watch walls outside the gantry bastions
        blocks += pillar(prefix: "FlankW", label: "West Flank Bastion", material: .brick, x: -9.6, z: z + 3.2, blockWidth: 1.6, blockHeight: 1.4, blockDepth: 1.6, count: 3)
        blocks.append(BlockSpec(id: "FlankCapW", label: "West Flank Coping", material: .oakTimber, position: SIMD3<Double>(-9.6, 4.55, z + 3.2), size: SIMD3<Double>(1.8, 0.7, 1.7)))
        blocks += pillar(prefix: "FlankE", label: "East Flank Bastion", material: .brick, x: 9.6, z: z + 3.2, blockWidth: 1.6, blockHeight: 1.4, blockDepth: 1.6, count: 3)
        blocks.append(BlockSpec(id: "FlankCapE", label: "East Flank Coping", material: .oakTimber, position: SIMD3<Double>(9.6, 4.55, z + 3.2), size: SIMD3<Double>(1.8, 0.7, 1.7)))

        // Three massive hanging pendulum shield blocks suspended from the gantry
        let pendulumConfigs: [(String, String, Double, Double, BlockMaterial)] = [
            ("PendL", "West Hanging Shield", -3.6, 3.8, .limestone),
            ("PendC", "Center Reinforced Ram", 0.0, 3.4, .reinforcedStone),
            ("PendR", "East Hanging Shield", 3.6, 3.8, .limestone)
        ]
        for (pid, label, px, py, mat) in pendulumConfigs {
            blocks.append(BlockSpec(
                id: pid,
                label: label,
                material: mat,
                position: SIMD3<Double>(px, py, z + 3.2),
                size: SIMD3<Double>(2.1, 2.2, 1.2),
                isChained: true
            ))
            chains.append(ChainSpec(
                id: "Chain_\(pid)",
                topBlockID: "GantryTop",
                topAnchor: SIMD3<Double>(px, -0.42, 0.0),
                bottomBlockID: pid,
                bottomAnchorLocal: SIMD3<Double>(0.0, 1.12, 0.0),
                linkCount: 8
            ))
        }

        // Wide Two-Story Brick & Oak Inner Courtyard Fortress (z - 2.0)
        for (idx, rx) in [-6.0, -3.0, 0.0, 3.0, 6.0].enumerated() {
            let mat: BlockMaterial = (idx == 0 || idx == 4) ? .limestone : .brick
            blocks += pillar(prefix: "RearP_\(idx)", label: "Courtyard Pillar", material: mat, x: rx, z: z - 2.0, blockWidth: 1.35, blockHeight: 1.55, blockDepth: 1.5, count: 4)
        }
        // 4 non-overlapping oak deck beams resting across the 5 courtyard piers (y = 6.2..6.9)
        for (idx, bx) in [-4.55, -1.55, 1.55, 4.55].enumerated() {
            blocks.append(BlockSpec(
                id: "RearDeck_\(idx)",
                label: "Courtyard Oak Deck",
                material: .oakTimber,
                position: SIMD3<Double>(bx, 6.55, z - 2.0),
                size: SIMD3<Double>(2.88, 0.7, 1.6)
            ))
        }
        // Upper 2nd-story limestone galleries (y = 6.9..9.7)
        for (idx, ux) in [-4.6, -1.6, 1.6, 4.6].enumerated() {
            blocks += pillar(prefix: "RearU_\(idx)", label: "Upper Gallery Wall", material: .limestone, x: ux, z: z - 2.0, baseY: 6.9, blockWidth: 1.25, blockHeight: 1.4, blockDepth: 1.4, count: 2)
        }
        blocks.append(BlockSpec(id: "RearRoofW", label: "West Keep Parapet", material: .reinforcedStone, position: SIMD3<Double>(-3.1, 10.1, z - 2.0), size: SIMD3<Double>(4.6, 0.8, 1.6)))
        blocks.append(BlockSpec(id: "RearRoofE", label: "East Keep Parapet", material: .reinforcedStone, position: SIMD3<Double>(3.1, 10.1, z - 2.0), size: SIMD3<Double>(4.6, 0.8, 1.6)))
        for (idx, mx) in [-4.8, -3.1, -1.4, 1.4, 3.1, 4.8].enumerated() {
            blocks.append(BlockSpec(id: "RearMerlon_\(idx)", label: "Keep Merlon", material: .limestone, position: SIMD3<Double>(mx, 10.95, z - 2.0), size: SIMD3<Double>(0.9, 0.9, 1.2)))
        }

        // Rear Citadel Watchtower behind the courtyard (z - 6.0)
        blocks += pillar(prefix: "BackTL", label: "Rear Tower Pier", material: .granite, x: -1.8, z: z - 6.0, blockWidth: 1.4, blockHeight: 1.6, blockDepth: 1.6, count: 4)
        blocks += pillar(prefix: "BackTR", label: "Rear Tower Pier", material: .granite, x: 1.8, z: z - 6.0, blockWidth: 1.4, blockHeight: 1.6, blockDepth: 1.6, count: 4)
        blocks.append(BlockSpec(id: "BackTRoof", label: "Rear Tower Deck", material: .reinforcedStone, position: SIMD3<Double>(0.0, 6.8, z - 6.0), size: SIMD3<Double>(5.4, 0.8, 1.7)))
        blocks.append(BlockSpec(id: "BackTCrownL", label: "Rear Tower Crown", material: .limestone, position: SIMD3<Double>(-1.4, 7.8, z - 6.0), size: SIMD3<Double>(1.2, 1.2, 1.2)))
        blocks.append(BlockSpec(id: "BackTCrownR", label: "Rear Tower Crown", material: .limestone, position: SIMD3<Double>(1.4, 7.8, z - 6.0), size: SIMD3<Double>(1.2, 1.2, 1.2)))

        return LevelDefinition(
            id: 3,
            name: "Swinging Pendulum Fort",
            subtitle: "Three chained pendulums shielding a sprawling two-story keep",
            difficulty: "Intermediate",
            engineeringConcept: "Momentum Transfer & Pendulum Impact",
            engineeringTip: "Fire a Heavy Granite ball into the center ram block — watch Newton's Cradle-style momentum transfer swing the chained block straight into the multi-story brick keep behind it!",
            defaultWindMS: SIMD3<Double>(-3.0, 0, 0),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 4 - Twin-Tower Citadel (Very Large: 86 blocks, 4 chains)
    static func makeTwinTowerCitadel() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Front Defensive Brick Rampart (z + 4.8)
        for (idx, fx) in [-7.0, -3.5, 0.0, 3.5, 7.0].enumerated() {
            blocks += pillar(prefix: "Rampart_\(idx)", label: "Outer Rampart Brick", material: .brick, x: fx, z: z + 4.8, blockWidth: 2.0, blockHeight: 1.15, blockDepth: 0.95, count: 2)
        }

        // Towering 6-Story West Spire + Belfry + Outer Flank Turret (x = -10.2 .. -5.2)
        blocks += pillar(prefix: "SpireWL", label: "West Spire Pillar", material: .granite, x: -8.0, z: z, blockWidth: 1.45, blockHeight: 1.75, blockDepth: 1.9, count: 6)
        blocks += pillar(prefix: "SpireWR", label: "West Spire Pillar", material: .granite, x: -5.2, z: z, blockWidth: 1.45, blockHeight: 1.75, blockDepth: 1.9, count: 6)
        blocks.append(BlockSpec(id: "SpireWCap", label: "West Spire Cap", material: .reinforcedStone, position: SIMD3<Double>(-6.6, 10.95, z), size: SIMD3<Double>(4.8, 0.9, 2.1)))
        blocks += pillar(prefix: "SpireWBL", label: "West Belfry Wall", material: .limestone, x: -8.0, z: z, baseY: 11.4, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.5, count: 2)
        blocks += pillar(prefix: "SpireWBR", label: "West Belfry Wall", material: .limestone, x: -5.6, z: z, baseY: 11.4, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.5, count: 2)
        blocks.append(BlockSpec(id: "SpireWTop", label: "West Belfry Roof", material: .granite, position: SIMD3<Double>(-6.8, 14.4, z), size: SIMD3<Double>(4.0, 0.8, 1.6)))
        blocks.append(BlockSpec(id: "SpireWFin1", label: "West Spire Finial", material: .limestone, position: SIMD3<Double>(-7.9, 15.3, z), size: SIMD3<Double>(1.0, 1.0, 1.1)))
        blocks.append(BlockSpec(id: "SpireWFin2", label: "West Spire Finial", material: .limestone, position: SIMD3<Double>(-5.7, 15.3, z), size: SIMD3<Double>(1.0, 1.0, 1.1)))
        blocks += pillar(prefix: "WestWing", label: "West Flank Turret", material: .brick, x: -10.2, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 1.6, count: 4)
        blocks.append(BlockSpec(id: "WestWingCap", label: "West Turret Cap", material: .oakTimber, position: SIMD3<Double>(-10.2, 6.75, z), size: SIMD3<Double>(1.8, 0.7, 1.7)))

        // Towering 6-Story East Spire + Belfry + Outer Flank Turret (x = +5.2 .. +10.2)
        blocks += pillar(prefix: "SpireEL", label: "East Spire Pillar", material: .granite, x: 5.2, z: z, blockWidth: 1.45, blockHeight: 1.75, blockDepth: 1.9, count: 6)
        blocks += pillar(prefix: "SpireER", label: "East Spire Pillar", material: .granite, x: 8.0, z: z, blockWidth: 1.45, blockHeight: 1.75, blockDepth: 1.9, count: 6)
        blocks.append(BlockSpec(id: "SpireECap", label: "East Spire Cap", material: .reinforcedStone, position: SIMD3<Double>(6.6, 10.95, z), size: SIMD3<Double>(4.8, 0.9, 2.1)))
        blocks += pillar(prefix: "SpireEBL", label: "East Belfry Wall", material: .limestone, x: 5.6, z: z, baseY: 11.4, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.5, count: 2)
        blocks += pillar(prefix: "SpireEBR", label: "East Belfry Wall", material: .limestone, x: 8.0, z: z, baseY: 11.4, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.5, count: 2)
        blocks.append(BlockSpec(id: "SpireETop", label: "East Belfry Roof", material: .granite, position: SIMD3<Double>(6.8, 14.4, z), size: SIMD3<Double>(4.0, 0.8, 1.6)))
        blocks.append(BlockSpec(id: "SpireEFin1", label: "East Spire Finial", material: .limestone, position: SIMD3<Double>(5.7, 15.3, z), size: SIMD3<Double>(1.0, 1.0, 1.1)))
        blocks.append(BlockSpec(id: "SpireEFin2", label: "East Spire Finial", material: .limestone, position: SIMD3<Double>(7.9, 15.3, z), size: SIMD3<Double>(1.0, 1.0, 1.1)))
        blocks += pillar(prefix: "EastWing", label: "East Flank Turret", material: .brick, x: 10.2, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 1.6, count: 4)
        blocks.append(BlockSpec(id: "EastWingCap", label: "East Turret Cap", material: .oakTimber, position: SIMD3<Double>(10.2, 6.75, z), size: SIMD3<Double>(1.8, 0.7, 1.7)))

        // Grand Sky-Arch Beam spanning between SpireWCap and SpireECap (balances vertical bridge loads cleanly!)
        blocks.append(BlockSpec(
            id: "CitadelArch",
            label: "Citadel Sky-Arch Beam",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 11.85, z),
            size: SIMD3<Double>(9.8, 0.9, 1.8)
        ))

        // Double-Decker Chained Suspension Sky-Bridges hanging vertically from the Citadel Sky-Arch!
        blocks.append(BlockSpec(
            id: "SkyBridge",
            label: "Upper Chained Sky-Bridge",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 7.8, z),
            size: SIMD3<Double>(6.8, 0.8, 1.6),
            isChained: true
        ))
        chains.append(ChainSpec(
            id: "BridgeChainW",
            topBlockID: "CitadelArch",
            topAnchor: SIMD3<Double>(-2.8, -0.46, 0.0),
            bottomBlockID: "SkyBridge",
            bottomAnchorLocal: SIMD3<Double>(-2.8, 0.42, 0.0),
            linkCount: 6
        ))
        chains.append(ChainSpec(
            id: "BridgeChainE",
            topBlockID: "CitadelArch",
            topAnchor: SIMD3<Double>(2.8, -0.46, 0.0),
            bottomBlockID: "SkyBridge",
            bottomAnchorLocal: SIMD3<Double>(2.8, 0.42, 0.0),
            linkCount: 6
        ))

        blocks.append(BlockSpec(
            id: "LowerBridge",
            label: "Lower Chained Walkway",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 4.3, z),
            size: SIMD3<Double>(5.2, 0.75, 1.4),
            isChained: true
        ))
        chains.append(ChainSpec(
            id: "LowerBridgeChainW",
            topBlockID: "SkyBridge",
            topAnchor: SIMD3<Double>(-2.1, -0.42, 0.0),
            bottomBlockID: "LowerBridge",
            bottomAnchorLocal: SIMD3<Double>(-2.1, 0.40, 0.0),
            linkCount: 5
        ))
        chains.append(ChainSpec(
            id: "LowerBridgeChainE",
            topBlockID: "SkyBridge",
            topAnchor: SIMD3<Double>(2.1, -0.42, 0.0),
            bottomBlockID: "LowerBridge",
            bottomAnchorLocal: SIMD3<Double>(2.1, 0.40, 0.0),
            linkCount: 5
        ))

        // Central Citadel Cathedral Hall behind the bridges (z - 4.5)
        for (idx, cx) in [-4.2, -1.4, 1.4, 4.2].enumerated() {
            blocks += pillar(prefix: "HallP_\(idx)", label: "Citadel Hall Pier", material: .limestone, x: cx, z: z - 4.5, blockWidth: 1.3, blockHeight: 1.5, blockDepth: 1.5, count: 4)
        }
        blocks.append(BlockSpec(id: "HallBeamW", label: "West Hall Timber", material: .oakTimber, position: SIMD3<Double>(-2.8, 6.4, z - 4.5), size: SIMD3<Double>(4.4, 0.8, 1.6)))
        blocks.append(BlockSpec(id: "HallBeamE", label: "East Hall Timber", material: .oakTimber, position: SIMD3<Double>(2.8, 6.4, z - 4.5), size: SIMD3<Double>(4.4, 0.8, 1.6)))
        blocks += pillar(prefix: "HallUL", label: "Sanctuary Belfry", material: .brick, x: -1.6, z: z - 4.5, baseY: 6.8, blockWidth: 1.15, blockHeight: 1.4, blockDepth: 1.4, count: 2)
        blocks += pillar(prefix: "HallUR", label: "Sanctuary Belfry", material: .brick, x: 1.6, z: z - 4.5, baseY: 6.8, blockWidth: 1.15, blockHeight: 1.4, blockDepth: 1.4, count: 2)
        blocks.append(BlockSpec(id: "HallRoof", label: "Sanctuary Crown", material: .reinforcedStone, position: SIMD3<Double>(0.0, 10.0, z - 4.5), size: SIMD3<Double>(4.8, 0.8, 1.6)))

        return LevelDefinition(
            id: 4,
            name: "Twin-Tower Citadel",
            subtitle: "6-story spires linked by double-decker chained sky-bridges",
            difficulty: "Hard",
            engineeringConcept: "Coupled Pendulums & Elastic Strain (ε = σ/E)",
            engineeringTip: "Enable Strain (ε) heatmap! Compare the flexible Oak Upper Sky-Bridge (E = 11.5 GPa) against the rigid Granite Spires (E = 52 GPa), or set both chained bridges swinging together!",
            defaultWindMS: SIMD3<Double>(4.5, 0, -1.5),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 5 - Grand Siege Fortress (Massive Finale: 104 blocks, 5 chains)
    static func makeGrandSiegeFortress() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // LAYER 1: Outer Curtain Wall & Battlements (z + 5.2) — 22 blocks
        for (idx, x) in [-8.8, -6.0, -3.2, 3.2, 6.0, 8.8].enumerated() {
            let mat: BlockMaterial = (idx == 0 || idx == 5) ? .limestone : .brick
            blocks += pillar(prefix: "Curtain_\(idx)", label: "Curtain Bastion", material: mat, x: x, z: z + 5.2, blockWidth: 1.6, blockHeight: 1.5, blockDepth: 1.2, count: 2)
        }
        blocks.append(BlockSpec(id: "CurtainLintelL", label: "West Curtain Coping", material: .oakTimber, position: SIMD3<Double>(-6.0, 3.35, z + 5.2), size: SIMD3<Double>(7.4, 0.7, 1.3)))
        blocks.append(BlockSpec(id: "CurtainLintelR", label: "East Curtain Coping", material: .oakTimber, position: SIMD3<Double>(6.0, 3.35, z + 5.2), size: SIMD3<Double>(7.4, 0.7, 1.3)))
        for (idx, mx) in [-8.8, -6.8, -4.8, -2.8, 2.8, 4.8, 6.8, 8.8].enumerated() {
            blocks.append(BlockSpec(id: "CurtainMerlon_\(idx)", label: "Curtain Merlon", material: .brick, position: SIMD3<Double>(mx, 4.2, z + 5.2), size: SIMD3<Double>(1.0, 1.0, 1.1)))
        }

        // LAYER 2: Middle Bailey Walls, Twin Flank Belfries & 3 Chained Shields (z - 0.5) — 46 blocks, 4 chains
        for (idx, x) in [-9.0, -6.2, -2.6, 2.6, 6.2, 9.0].enumerated() {
            blocks += pillar(prefix: "KeepBase_\(idx)", label: "Fortress Pier", material: .granite, x: x, z: z - 0.5, blockWidth: 1.6, blockHeight: 1.8, blockDepth: 2.0, count: 4)
        }
        blocks.append(BlockSpec(id: "KeepFloorL", label: "West Tower Deck", material: .reinforcedStone, position: SIMD3<Double>(-7.6, 7.65, z - 0.5), size: SIMD3<Double>(4.8, 0.9, 2.2)))
        blocks.append(BlockSpec(id: "KeepFloorR", label: "East Tower Deck", material: .reinforcedStone, position: SIMD3<Double>(7.6, 7.65, z - 0.5), size: SIMD3<Double>(4.8, 0.9, 2.2)))
        blocks.append(BlockSpec(id: "KeepBridge", label: "Central Gate Arch", material: .reinforcedStone, position: SIMD3<Double>(0.0, 7.65, z - 0.5), size: SIMD3<Double>(7.2, 0.9, 2.1)))

        // West & East Flank Belfry Turrets (baseY = 8.1)
        blocks += pillar(prefix: "BelfryWL", label: "West Belfry Wall", material: .limestone, x: -8.8, z: z - 0.5, baseY: 8.1, blockWidth: 1.2, blockHeight: 1.5, blockDepth: 1.6, count: 2)
        blocks += pillar(prefix: "BelfryWR", label: "West Belfry Wall", material: .limestone, x: -6.4, z: z - 0.5, baseY: 8.1, blockWidth: 1.2, blockHeight: 1.5, blockDepth: 1.6, count: 2)
        blocks.append(BlockSpec(id: "BelfryWRoof", label: "West Belfry Roof", material: .granite, position: SIMD3<Double>(-7.6, 11.5, z - 0.5), size: SIMD3<Double>(4.2, 0.8, 1.8)))
        blocks.append(BlockSpec(id: "BelfryWM1", label: "West Belfry Merlon", material: .limestone, position: SIMD3<Double>(-8.8, 12.35, z - 0.5), size: SIMD3<Double>(0.9, 0.9, 1.2)))
        blocks.append(BlockSpec(id: "BelfryWM2", label: "West Belfry Merlon", material: .limestone, position: SIMD3<Double>(-6.4, 12.35, z - 0.5), size: SIMD3<Double>(0.9, 0.9, 1.2)))

        blocks += pillar(prefix: "BelfryEL", label: "East Belfry Wall", material: .limestone, x: 6.4, z: z - 0.5, baseY: 8.1, blockWidth: 1.2, blockHeight: 1.5, blockDepth: 1.6, count: 2)
        blocks += pillar(prefix: "BelfryER", label: "East Belfry Wall", material: .limestone, x: 8.8, z: z - 0.5, baseY: 8.1, blockWidth: 1.2, blockHeight: 1.5, blockDepth: 1.6, count: 2)
        blocks.append(BlockSpec(id: "BelfryERoof", label: "East Belfry Roof", material: .granite, position: SIMD3<Double>(7.6, 11.5, z - 0.5), size: SIMD3<Double>(4.2, 0.8, 1.8)))
        blocks.append(BlockSpec(id: "BelfryEM1", label: "East Belfry Merlon", material: .limestone, position: SIMD3<Double>(6.4, 12.35, z - 0.5), size: SIMD3<Double>(0.9, 0.9, 1.2)))
        blocks.append(BlockSpec(id: "BelfryEM2", label: "East Belfry Merlon", material: .limestone, position: SIMD3<Double>(8.8, 12.35, z - 0.5), size: SIMD3<Double>(0.9, 0.9, 1.2)))

        // Central Dual-Chained Gate Shield
        blocks.append(BlockSpec(
            id: "FortressBell",
            label: "Chained Gate Shield",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 4.0, z - 0.5),
            size: SIMD3<Double>(2.6, 2.1, 1.0),
            isChained: true
        ))
        chains.append(ChainSpec(
            id: "FortChainL",
            topBlockID: "KeepBridge",
            topAnchor: SIMD3<Double>(-0.9, -0.46, 0.0),
            bottomBlockID: "FortressBell",
            bottomAnchorLocal: SIMD3<Double>(-0.9, 1.06, 0.0),
            linkCount: 5
        ))
        chains.append(ChainSpec(
            id: "FortChainR",
            topBlockID: "KeepBridge",
            topAnchor: SIMD3<Double>(0.9, -0.46, 0.0),
            bottomBlockID: "FortressBell",
            bottomAnchorLocal: SIMD3<Double>(0.9, 1.06, 0.0),
            linkCount: 5
        ))

        // Flank Reinforced Gantry Beams & Hanging Chained Shields (clear of belfries ±5.8)
        blocks.append(BlockSpec(id: "FlankBeamL", label: "West Hoist Beam", material: .reinforcedStone, position: SIMD3<Double>(-4.4, 8.45, z - 0.5), size: SIMD3<Double>(2.6, 0.7, 1.5)))
        blocks.append(BlockSpec(id: "FlankShieldL", label: "West Hanging Shield", material: .oakTimber, position: SIMD3<Double>(-4.4, 4.2, z - 0.5), size: SIMD3<Double>(1.5, 1.8, 1.0), isChained: true))
        chains.append(ChainSpec(id: "FlankChainL", topBlockID: "FlankBeamL", topAnchor: SIMD3<Double>(0.0, -0.36, 0.0), bottomBlockID: "FlankShieldL", bottomAnchorLocal: SIMD3<Double>(0.0, 0.92, 0.0), linkCount: 5))

        blocks.append(BlockSpec(id: "FlankBeamR", label: "East Hoist Beam", material: .reinforcedStone, position: SIMD3<Double>(4.4, 8.45, z - 0.5), size: SIMD3<Double>(2.6, 0.7, 1.5)))
        blocks.append(BlockSpec(id: "FlankShieldR", label: "East Hanging Shield", material: .oakTimber, position: SIMD3<Double>(4.4, 4.2, z - 0.5), size: SIMD3<Double>(1.5, 1.8, 1.0), isChained: true))
        chains.append(ChainSpec(id: "FlankChainR", topBlockID: "FlankBeamR", topAnchor: SIMD3<Double>(0.0, -0.36, 0.0), bottomBlockID: "FlankShieldR", bottomAnchorLocal: SIMD3<Double>(0.0, 0.92, 0.0), linkCount: 5))

        // LAYER 3: Towering 7-Story Inner Citadel Keep (z - 6.0) — 36 blocks, 1 chain
        for (idx, x) in [-4.6, -1.8, 1.8, 4.6].enumerated() {
            let mat: BlockMaterial = (idx == 1 || idx == 2) ? .granite : .limestone
            blocks += pillar(prefix: "InnerKeep_\(idx)", label: "Inner Citadel Pier", material: mat, x: x, z: z - 6.0, blockWidth: 1.5, blockHeight: 1.8, blockDepth: 1.9, count: 6)
        }
        blocks.append(BlockSpec(id: "InnerDeckL", label: "Inner Citadel Deck", material: .reinforcedStone, position: SIMD3<Double>(-3.2, 11.25, z - 6.0), size: SIMD3<Double>(4.6, 0.9, 2.1)))
        blocks.append(BlockSpec(id: "InnerDeckR", label: "Inner Citadel Deck", material: .reinforcedStone, position: SIMD3<Double>(3.2, 11.25, z - 6.0), size: SIMD3<Double>(4.6, 0.9, 2.1)))
        blocks.append(BlockSpec(id: "InnerArch", label: "Citadel Crown Arch", material: .reinforcedStone, position: SIMD3<Double>(0.0, 12.15, z - 6.0), size: SIMD3<Double>(6.2, 0.9, 1.9)))

        // Chained Cast-Iron Bell inside the towering inner citadel keep
        blocks.append(BlockSpec(id: "CitadelBell", label: "Chained Citadel Bell", material: .castIron, position: SIMD3<Double>(0.0, 7.6, z - 6.0), size: SIMD3<Double>(1.4, 1.4, 1.2), isChained: true))
        chains.append(ChainSpec(id: "CitadelBellChain", topBlockID: "InnerArch", topAnchor: SIMD3<Double>(0.0, -0.46, 0.0), bottomBlockID: "CitadelBell", bottomAnchorLocal: SIMD3<Double>(0.0, 0.72, 0.0), linkCount: 6))

        // Upper Citadel Spire & Crowning Battlements (y = 12.6..17.4!)
        blocks += pillar(prefix: "CitL", label: "Citadel Spire Wall", material: .brick, x: -1.9, z: z - 6.0, baseY: 12.6, blockWidth: 1.2, blockHeight: 1.5, blockDepth: 1.5, count: 2)
        blocks += pillar(prefix: "CitR", label: "Citadel Spire Wall", material: .brick, x: 1.9, z: z - 6.0, baseY: 12.6, blockWidth: 1.2, blockHeight: 1.5, blockDepth: 1.5, count: 2)
        blocks.append(BlockSpec(id: "CitRoof", label: "Grand Citadel Crown", material: .granite, position: SIMD3<Double>(0.0, 16.05, z - 6.0), size: SIMD3<Double>(5.4, 0.9, 1.7)))
        for (idx, mx) in [-2.0, 0.0, 2.0].enumerated() {
            blocks.append(BlockSpec(id: "CitMerlon_\(idx)", label: "Citadel Battlement", material: .limestone, position: SIMD3<Double>(mx, 16.95, z - 6.0), size: SIMD3<Double>(1.0, 0.9, 1.2)))
        }

        return LevelDefinition(
            id: 5,
            name: "Grand Siege Fortress",
            subtitle: "100+ block multi-walled castle, 5 chains & towering inner keep",
            difficulty: "Master",
            engineeringConcept: "Progressive Collapse & Load Redistribution",
            engineeringTip: "Smash through the outer curtain wall or arc high-angle shots right over it into the 17m-tall inner citadel keep — watch load redistribute across piers before triggering massive progressive collapse!",
            defaultWindMS: SIMD3<Double>(-5.5, 0, 2.0),
            blocks: blocks,
            chains: chains
        )
    }
}
