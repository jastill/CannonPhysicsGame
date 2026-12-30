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
    /// If true, block is a fixed immovable anchor (e.g. embedded bedrock plinth or fixed jib post).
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

    /// All 5 hand-crafted fortresses & castles.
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

    // Helper: creates a clean stack of blocks with zero overlap.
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

    // MARK: Level 1 - Stone Watchtower Outpost
    static func makeWatchtowerOutpost() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Left and right main granite base columns (3 tiers each, height = 1.6m each -> 4.8m total)
        blocks += pillar(prefix: "LCol", label: "West Pier", material: .granite, x: -2.4, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 1.8, count: 3)
        blocks += pillar(prefix: "RCol", label: "East Pier", material: .granite, x: 2.4, z: z, blockWidth: 1.5, blockHeight: 1.6, blockDepth: 1.8, count: 3)

        // Back buttress column for 3D depth
        blocks += pillar(prefix: "BCol", label: "Rear Buttress", material: .limestone, x: 0.0, z: z - 2.2, blockWidth: 2.0, blockHeight: 1.6, blockDepth: 1.4, count: 3)

        // Central timber lintel spanning the two piers at y = 4.8 + 0.45 = 5.25
        blocks.append(BlockSpec(
            id: "MainLintel",
            label: "Oak Main Lintel",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 5.25, z),
            size: SIMD3<Double>(6.8, 0.9, 1.7)
        ))

        // Upper watchtower walls on top of lintel (y = 5.7)
        blocks += pillar(prefix: "UL", label: "Upper West Wall", material: .limestone, x: -2.0, z: z, baseY: 5.7, blockWidth: 1.3, blockHeight: 1.4, blockDepth: 1.5, count: 2)
        blocks += pillar(prefix: "UR", label: "Upper East Wall", material: .limestone, x: 2.0, z: z, baseY: 5.7, blockWidth: 1.3, blockHeight: 1.4, blockDepth: 1.5, count: 2)

        // Roof cap beam (y = 8.5 + 0.4 = 8.9)
        blocks.append(BlockSpec(
            id: "RoofCap",
            label: "Crown Parapet Beam",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 8.9, z),
            size: SIMD3<Double>(6.2, 0.8, 1.7)
        ))

        // Crenelations (merlons) on top (y = 9.3 + 0.5 = 9.8)
        for (idx, mx) in [-2.3, 0.0, 2.3].enumerated() {
            blocks.append(BlockSpec(
                id: "Merlon_\(idx)",
                label: "Battlement Merlon",
                material: .limestone,
                position: SIMD3<Double>(mx, 9.8, z),
                size: SIMD3<Double>(1.0, 1.0, 1.2)
            ))
        }

        // Fully dynamic two-post oak timber hoist frame off the right side holding the swinging chained counterweight!
        // Symmetrically supported under real gravity so shooting either timber post or crossbeam collapses it.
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

        // Courtyard two-tier brick wall in front (knocks apart cleanly into tumbling bricks)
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
            subtitle: "Masonry piers, oak lintel & chained hoist block",
            difficulty: "Beginner",
            engineeringConcept: "Overburden Stress & Friction",
            engineeringTip: "Switch to Stress (σ) view to see how the bottom granite piers carry the weight of the entire tower. Hit the chained counterweight to see pendulum tension spike!",
            defaultWindMS: SIMD3<Double>(0, 0, 0),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 2 - Chain-Bridge Gatehouse
    static func makeChainBridgeGatehouse() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // West Gate Tower (x = -5.2)
        blocks += pillar(prefix: "WTL", label: "West Tower Outer", material: .granite, x: -6.6, z: z, blockWidth: 1.5, blockHeight: 1.7, blockDepth: 2.2, count: 4)
        blocks += pillar(prefix: "WTR", label: "West Tower Inner", material: .granite, x: -3.8, z: z, blockWidth: 1.5, blockHeight: 1.7, blockDepth: 2.2, count: 4)
        blocks.append(BlockSpec(
            id: "WTCap",
            label: "West Turret Deck",
            material: .reinforcedStone,
            position: SIMD3<Double>(-5.2, 7.25, z),
            size: SIMD3<Double>(4.8, 0.9, 2.4)
        ))
        blocks.append(BlockSpec(id: "WTM1", label: "West Merlon", material: .limestone, position: SIMD3<Double>(-6.8, 8.2, z), size: SIMD3<Double>(1.0, 1.0, 1.4)))
        blocks.append(BlockSpec(id: "WTM2", label: "West Merlon", material: .limestone, position: SIMD3<Double>(-4.2, 8.2, z), size: SIMD3<Double>(1.0, 1.0, 1.4)))

        // East Gate Tower (x = +5.2)
        blocks += pillar(prefix: "ETL", label: "East Tower Inner", material: .granite, x: 3.8, z: z, blockWidth: 1.5, blockHeight: 1.7, blockDepth: 2.2, count: 4)
        blocks += pillar(prefix: "ETR", label: "East Tower Outer", material: .granite, x: 6.6, z: z, blockWidth: 1.5, blockHeight: 1.7, blockDepth: 2.2, count: 4)
        blocks.append(BlockSpec(
            id: "ETCap",
            label: "East Turret Deck",
            material: .reinforcedStone,
            position: SIMD3<Double>(5.2, 7.25, z),
            size: SIMD3<Double>(4.8, 0.9, 2.4)
        ))
        blocks.append(BlockSpec(id: "ETM1", label: "East Merlon", material: .limestone, position: SIMD3<Double>(4.2, 8.2, z), size: SIMD3<Double>(1.0, 1.0, 1.4)))
        blocks.append(BlockSpec(id: "ETM2", label: "East Merlon", material: .limestone, position: SIMD3<Double>(6.8, 8.2, z), size: SIMD3<Double>(1.0, 1.0, 1.4)))

        // Overhead stone arch beam spanning the gatehouse (anchor for hanging portcullis)
        blocks.append(BlockSpec(
            id: "GateArch",
            label: "Gatehouse Arch Beam",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 8.15, z),
            size: SIMD3<Double>(6.6, 0.9, 1.8)
        ))

        // Hanging Portcullis / Drawbridge slab suspended on TWO chains from the Gatehouse Arch!
        blocks.append(BlockSpec(
            id: "HangingGate",
            label: "Chained Portcullis Slab",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 3.6, z),
            size: SIMD3<Double>(4.6, 2.2, 0.85),
            isChained: true
        ))

        chains.append(ChainSpec(
            id: "GateChainL",
            topBlockID: "GateArch",
            topAnchor: SIMD3<Double>(-1.7, -0.46, 0.0),
            bottomBlockID: "HangingGate",
            bottomAnchorLocal: SIMD3<Double>(-1.7, 1.12, 0.0),
            linkCount: 6
        ))
        chains.append(ChainSpec(
            id: "GateChainR",
            topBlockID: "GateArch",
            topAnchor: SIMD3<Double>(1.7, -0.46, 0.0),
            bottomBlockID: "HangingGate",
            bottomAnchorLocal: SIMD3<Double>(1.7, 1.12, 0.0),
            linkCount: 6
        ))

        // Inner guard keep behind the gatehouse
        blocks += pillar(prefix: "KeepL", label: "Inner Keep Pier", material: .brick, x: -1.6, z: z - 4.2, blockWidth: 1.4, blockHeight: 1.5, blockDepth: 1.6, count: 3)
        blocks += pillar(prefix: "KeepR", label: "Inner Keep Pier", material: .brick, x: 1.6, z: z - 4.2, blockWidth: 1.4, blockHeight: 1.5, blockDepth: 1.6, count: 3)
        blocks.append(BlockSpec(
            id: "KeepRoof",
            label: "Inner Keep Roof",
            material: .limestone,
            position: SIMD3<Double>(0.0, 4.95, z - 4.2),
            size: SIMD3<Double>(5.2, 0.9, 2.0)
        ))

        return LevelDefinition(
            id: 2,
            name: "Chain-Bridge Gatehouse",
            subtitle: "Twin stone towers with a dual-chained rocking portcullis",
            difficulty: "Intermediate",
            engineeringConcept: "Dual-Chain Tension & Rocking Dynamics",
            engineeringTip: "Strike one corner of the chained portcullis to create asymmetric chain tension and torsional rocking — or smash the arch beam to drop the entire gate!",
            defaultWindMS: SIMD3<Double>(2.5, 0, 0),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 3 - Swinging Pendulum Fort
    static func makeSwingingPendulumFort() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Heavy anchored steel-and-oak overhead gantry spanning the fort entrance (rests atop y = 9.5 bastions)
        blocks.append(BlockSpec(
            id: "GantryTop",
            label: "Fortress Gantry Crossbeam",
            material: .castIron,
            position: SIMD3<Double>(0.0, 9.9, z + 2.6),
            size: SIMD3<Double>(15.6, 0.8, 1.3),
            isStaticAnchor: true
        ))

        // Side masonry pillars framing the gantry
        blocks += pillar(prefix: "GLeft", label: "West Gantry Bastion", material: .granite, x: -6.8, z: z + 2.6, blockWidth: 1.8, blockHeight: 1.9, blockDepth: 2.0, count: 5)
        blocks += pillar(prefix: "GRight", label: "East Gantry Bastion", material: .granite, x: 6.8, z: z + 2.6, blockWidth: 1.8, blockHeight: 1.9, blockDepth: 2.0, count: 5)

        // Three massive hanging pendulum shield blocks suspended from the gantry!
        let pendulumConfigs: [(String, String, Double, Double, BlockMaterial)] = [
            ("PendL", "West Hanging Shield", -3.4, 3.8, .limestone),
            ("PendC", "Center Reinforced Ram", 0.0, 3.4, .reinforcedStone),
            ("PendR", "East Hanging Shield", 3.4, 3.8, .limestone)
        ]

        for (pid, label, px, py, mat) in pendulumConfigs {
            blocks.append(BlockSpec(
                id: pid,
                label: label,
                material: mat,
                position: SIMD3<Double>(px, py, z + 2.6),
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

        // Rear fragile brick & oak fortress behind the hanging shields (hit the pendulums to slam them into the rear fort!)
        for (idx, x) in [-3.4, 0.0, 3.4].enumerated() {
            blocks += pillar(prefix: "RearP_\(idx)", label: "Courtyard Pillar", material: .brick, x: x, z: z - 2.0, blockWidth: 1.4, blockHeight: 1.6, blockDepth: 1.4, count: 4)
        }
        blocks.append(BlockSpec(
            id: "RearBeam1",
            label: "West Courtyard Timber",
            material: .oakTimber,
            position: SIMD3<Double>(-1.95, 6.8, z - 2.0),
            size: SIMD3<Double>(3.8, 0.8, 1.6)
        ))
        blocks.append(BlockSpec(
            id: "RearBeam2",
            label: "East Courtyard Timber",
            material: .oakTimber,
            position: SIMD3<Double>(1.95, 6.8, z - 2.0),
            size: SIMD3<Double>(3.8, 0.8, 1.6)
        ))
        blocks.append(BlockSpec(
            id: "RearCrown",
            label: "Keep Crown Stone",
            material: .limestone,
            position: SIMD3<Double>(0.0, 8.0, z - 2.0),
            size: SIMD3<Double>(4.6, 1.6, 1.5)
        ))

        return LevelDefinition(
            id: 3,
            name: "Swinging Pendulum Fort",
            subtitle: "Three chained hanging blocks guarding a brick courtyard",
            difficulty: "Intermediate",
            engineeringConcept: "Momentum Transfer & Pendulum Impact",
            engineeringTip: "Fire a Heavy Granite ball into the center iron pendulum — watch Newton's Cradle-style momentum transfer swing the chained block straight into the brick keep behind it!",
            defaultWindMS: SIMD3<Double>(-3.0, 0, 0),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 4 - Twin-Tower Citadel
    static func makeTwinTowerCitadel() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Tall West Spire (x = -5.6)
        blocks += pillar(prefix: "SpireWL", label: "West Spire Pillar", material: .granite, x: -6.8, z: z, blockWidth: 1.4, blockHeight: 1.8, blockDepth: 1.8, count: 5)
        blocks += pillar(prefix: "SpireWR", label: "West Spire Pillar", material: .granite, x: -4.4, z: z, blockWidth: 1.4, blockHeight: 1.8, blockDepth: 1.8, count: 5)
        blocks.append(BlockSpec(id: "SpireWCap", label: "West Spire Cap", material: .reinforcedStone, position: SIMD3<Double>(-5.6, 9.45, z), size: SIMD3<Double>(4.4, 0.9, 2.0)))
        blocks.append(BlockSpec(id: "SpireWTop", label: "West Spire Finial", material: .limestone, position: SIMD3<Double>(-5.6, 10.65, z), size: SIMD3<Double>(1.8, 1.5, 1.6)))

        // Tall East Spire (x = +5.6)
        blocks += pillar(prefix: "SpireEL", label: "East Spire Pillar", material: .granite, x: 4.4, z: z, blockWidth: 1.4, blockHeight: 1.8, blockDepth: 1.8, count: 5)
        blocks += pillar(prefix: "SpireER", label: "East Spire Pillar", material: .granite, x: 6.8, z: z, blockWidth: 1.4, blockHeight: 1.8, blockDepth: 1.8, count: 5)
        blocks.append(BlockSpec(id: "SpireECap", label: "East Spire Cap", material: .reinforcedStone, position: SIMD3<Double>(5.6, 9.45, z), size: SIMD3<Double>(4.4, 0.9, 2.0)))
        blocks.append(BlockSpec(id: "SpireETop", label: "East Spire Finial", material: .limestone, position: SIMD3<Double>(5.6, 10.65, z), size: SIMD3<Double>(1.8, 1.5, 1.6)))

        // Chained Suspension Sky-Bridge hanging between the two spire caps!
        blocks.append(BlockSpec(
            id: "SkyBridge",
            label: "Chained Sky-Bridge Deck",
            material: .oakTimber,
            position: SIMD3<Double>(0.0, 5.4, z),
            size: SIMD3<Double>(6.2, 0.85, 1.6),
            isChained: true
        ))

        chains.append(ChainSpec(
            id: "BridgeChainW",
            topBlockID: "SpireWCap",
            topAnchor: SIMD3<Double>(2.0, -0.46, 0.0),
            bottomBlockID: "SkyBridge",
            bottomAnchorLocal: SIMD3<Double>(-2.7, 0.44, 0.0),
            linkCount: 6
        ))
        chains.append(ChainSpec(
            id: "BridgeChainE",
            topBlockID: "SpireECap",
            topAnchor: SIMD3<Double>(-2.0, -0.46, 0.0),
            bottomBlockID: "SkyBridge",
            bottomAnchorLocal: SIMD3<Double>(2.7, 0.44, 0.0),
            linkCount: 6
        ))

        // Lower central sanctuary beneath the sky-bridge
        blocks += pillar(prefix: "SancL", label: "Sanctuary Wall", material: .brick, x: -1.8, z: z, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.5, count: 2)
        blocks += pillar(prefix: "SancR", label: "Sanctuary Wall", material: .brick, x: 1.8, z: z, blockWidth: 1.1, blockHeight: 1.3, blockDepth: 1.5, count: 2)
        blocks.append(BlockSpec(id: "SancRoof", label: "Sanctuary Lintel", material: .oakTimber, position: SIMD3<Double>(0.0, 3.0, z), size: SIMD3<Double>(5.0, 0.8, 1.6)))

        return LevelDefinition(
            id: 4,
            name: "Twin-Tower Citadel",
            subtitle: "High spires linked by a suspended chained sky-bridge",
            difficulty: "Hard",
            engineeringConcept: "Elastic Strain (ε = σ/E) Comparison",
            engineeringTip: "Enable Strain (ε) heatmap! Compare the flexible Oak Sky-Bridge (E = 11.5 GPa) against the rigid Granite Spires (E = 52 GPa) under impact.",
            defaultWindMS: SIMD3<Double>(4.5, 0, -1.5),
            blocks: blocks,
            chains: chains
        )
    }

    // MARK: Level 5 - Grand Siege Fortress
    static func makeGrandSiegeFortress() -> LevelDefinition {
        var blocks: [BlockSpec] = []
        var chains: [ChainSpec] = []
        let z = castleZ

        // Outer Curtain Wall (z + 4.2) with battlements
        for (idx, x) in [-5.4, -2.7, 2.7, 5.4].enumerated() {
            blocks += pillar(prefix: "Curtain_\(idx)", label: "Curtain Bastion", material: .limestone, x: x, z: z + 4.2, blockWidth: 2.0, blockHeight: 1.5, blockDepth: 1.2, count: 2)
        }
        blocks.append(BlockSpec(id: "CurtainLintelL", label: "West Curtain Coping", material: .oakTimber, position: SIMD3<Double>(-4.05, 3.35, z + 4.2), size: SIMD3<Double>(4.9, 0.7, 1.3)))
        blocks.append(BlockSpec(id: "CurtainLintelR", label: "East Curtain Coping", material: .oakTimber, position: SIMD3<Double>(4.05, 3.35, z + 4.2), size: SIMD3<Double>(4.9, 0.7, 1.3)))

        // Grand Keep Base (z - 0.5)
        for (idx, x) in [-5.0, -2.2, 2.2, 5.0].enumerated() {
            blocks += pillar(prefix: "KeepBase_\(idx)", label: "Fortress Pier", material: .granite, x: x, z: z - 0.5, blockWidth: 1.6, blockHeight: 1.8, blockDepth: 2.0, count: 4)
        }
        // Main Keep Floor Beams (y = 7.2 + 0.45 = 7.65)
        blocks.append(BlockSpec(id: "KeepFloorL", label: "West Keep Slab", material: .reinforcedStone, position: SIMD3<Double>(-3.6, 7.65, z - 0.5), size: SIMD3<Double>(4.8, 0.9, 2.2)))
        blocks.append(BlockSpec(id: "KeepFloorR", label: "East Keep Slab", material: .reinforcedStone, position: SIMD3<Double>(3.6, 7.65, z - 0.5), size: SIMD3<Double>(4.8, 0.9, 2.2)))
        blocks.append(BlockSpec(id: "KeepBridge", label: "Central Keep Arch", material: .reinforcedStone, position: SIMD3<Double>(0.0, 8.55, z - 0.5), size: SIMD3<Double>(5.8, 0.9, 1.8)))

        // Central Citadel Tower (on top of KeepBridge, y = 9.0)
        blocks += pillar(prefix: "CitL", label: "Citadel Belfry", material: .brick, x: -1.6, z: z - 0.5, baseY: 9.0, blockWidth: 1.3, blockHeight: 1.5, blockDepth: 1.6, count: 2)
        blocks += pillar(prefix: "CitR", label: "Citadel Belfry", material: .brick, x: 1.6, z: z - 0.5, baseY: 9.0, blockWidth: 1.3, blockHeight: 1.5, blockDepth: 1.6, count: 2)
        blocks.append(BlockSpec(id: "CitRoof", label: "Citadel Crown", material: .granite, position: SIMD3<Double>(0.0, 12.45, z - 0.5), size: SIMD3<Double>(4.8, 0.9, 1.8)))

        // Hanging Chained Gate Shield in the central keep arch!
        blocks.append(BlockSpec(
            id: "FortressBell",
            label: "Chained Gate Shield",
            material: .reinforcedStone,
            position: SIMD3<Double>(0.0, 4.4, z - 0.5),
            size: SIMD3<Double>(2.0, 2.0, 1.0),
            isChained: true
        ))
        chains.append(ChainSpec(
            id: "FortChainL",
            topBlockID: "KeepBridge",
            topAnchor: SIMD3<Double>(-0.7, -0.46, 0.0),
            bottomBlockID: "FortressBell",
            bottomAnchorLocal: SIMD3<Double>(-0.7, 1.02, 0.0),
            linkCount: 5
        ))
        chains.append(ChainSpec(
            id: "FortChainR",
            topBlockID: "KeepBridge",
            topAnchor: SIMD3<Double>(0.7, -0.46, 0.0),
            bottomBlockID: "FortressBell",
            bottomAnchorLocal: SIMD3<Double>(0.7, 1.02, 0.0),
            linkCount: 5
        ))

        return LevelDefinition(
            id: 5,
            name: "Grand Siege Fortress",
            subtitle: "Curtain walls, multi-tier granite keep & chained iron shield",
            difficulty: "Master",
            engineeringConcept: "Progressive Collapse & Load Redistribution",
            engineeringTip: "Watch how removing one load-bearing granite pier redistributes compressive stress across neighboring columns before triggering progressive collapse!",
            defaultWindMS: SIMD3<Double>(-5.5, 0, 2.0),
            blocks: blocks,
            chains: chains
        )
    }
}
