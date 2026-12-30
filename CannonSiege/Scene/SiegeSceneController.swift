import Foundation
import SceneKit
import SwiftUI
import UIKit
import simd

/// Tracks an active cannonball in flight so aerodynamic drag, trail, and telemetry update each physics tick.
private struct ActiveProjectile {
    let id: UUID
    let node: SCNNode
    let type: ProjectileType
    let launchOrigin: SIMD3<Double>
    let launchTime: TimeInterval
    var trailCounter: Int = 0
    var hasHitStructure: Bool = false
    var impactTime: TimeInterval?
}

/// Main SceneKit game & physics simulation controller.
/// Owns the 3D scene, cannon rig, castle structure, real aerodynamic projectile forces,
/// collision impulse collection, stress/strain heatmaps, 3D force vectors, and camera tracking.
final class SiegeSceneController: NSObject, ObservableObject, @unchecked Sendable {

    // MARK: - Published UI State (updated on MainActor)
    @Published var currentLevel: LevelDefinition = LevelDefinition.allLevels[0]
    static let minMuzzleSpeedMS: Double = 22.0
    static let maxMuzzleSpeedMS: Double = 78.0

    @Published var pitchDegrees: Double = 10.0
    @Published var yawDegrees: Double = 0.0
    @Published var muzzleSpeedMS: Double = 46.0
    @Published var selectedProjectile: ProjectileType = .castIron
    @Published var visualizationMode: VisualizationMode = .realistic
    @Published var showForceVectors: Bool = false
    @Published var showTrajectoryArc: Bool = true
    @Published var showVacuumComparison: Bool = true
    @Published var cameraMode: CameraMode = .cannonForward
    @Published var simulationSpeed: Double = 1.0
    @Published var isPaused: Bool = false
    @Published var windVelocityMS: SIMD3<Double> = .zero

    @Published var projectileTelemetry = ProjectileTelemetry()
    @Published var structureTelemetry = StructureTelemetry()
    @Published var selectedBlockID: String?
    @Published var selectedBlockState: BlockStressState?
    @Published var currentPrediction: BallisticPrediction?
    @Published var aimedTargetLabel: String?

    // MARK: - SceneKit Core
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let sunLightNode = SCNNode()
    private let windFlagNode = SCNNode()

    private var cannonRig: CannonRig!
    private var builtStructure: BuiltStructure?
    private let forceOverlay = ForceVectorOverlay()
    private let structuralEngine = StructuralPhysicsEngine()

    private var activeProjectiles: [ActiveProjectile] = []
    private var trailNodes: [SCNNode] = []
    private var shatterShardNodes: [SCNNode] = []
    private var lastAppliedCrackStage: [String: Int] = [:]
    private var lastImpactPointByBlock: [String: SIMD3<Double>] = [:]
    private var shotsFiredCount: Int = 0

    // Thread-safe synchronization between SceneKit's physics thread and MainActor
    private let stateLock = NSLock()
    private var pendingImpacts: [ImpactEvent] = []
    private var simWindVelocity: SIMD3<Double> = .zero
    private var simVisualizationMode: VisualizationMode = .realistic
    private var simShowForceVectors: Bool = false
    private var simSelectedBlockID: String?
    private var simCameraMode: CameraMode = .cannonForward
    private var simPitchDegrees: Double = 14.0
    private var simYawDegrees: Double = 0.0
    private var simOrbitYaw: Float = 0.35
    private var simOrbitPitch: Float = 0.28
    private var simOrbitDistance: Float = 26.0

    private var lastPhysicsTime: TimeInterval = 0
    private var lastHUDPublishTime: TimeInterval = 0
    private var levelLoadTime: TimeInterval = 0
    private var latestProjectileTelemetry = ProjectileTelemetry()

    // Cached heatmap materials per block to avoid allocation during simulation
    private var heatmapMaterials: [String: SCNMaterial] = [:]
    private var chainTensionMaterials: [String: SCNMaterial] = [:]

    override init() {
        super.init()
        setupWorld()
    }

    // MARK: - Scene Construction
    @MainActor
    func initializeIfNeeded() {
        guard cannonRig == nil else { return }
        scene.background.contents = ProceduralTextures.shared.skyGradientImage()
        buildEnvironment()
        cannonRig = CannonRig()
        scene.rootNode.addChildNode(cannonRig.rootNode)
        scene.rootNode.addChildNode(forceOverlay.rootNode)
        loadLevel(LevelDefinition.allLevels[0])
    }

    private func setupWorld() {
        // Real Earth gravity and high-frequency 120 Hz solver for rock-solid stacked masonry & chains
        scene.physicsWorld.gravity = SCNVector3(0, Float(-PhysicsConstants.gravity), 0)
        scene.physicsWorld.timeStep = PhysicsConstants.fixedTimeStep
        scene.physicsWorld.speed = 1.0
        scene.physicsWorld.contactDelegate = self

        // Camera setup
        let camera = SCNCamera()
        camera.fieldOfView = 56
        camera.zNear = 0.2
        camera.zFar = 280.0
        camera.wantsHDR = true
        camera.bloomIntensity = 0.25
        camera.bloomThreshold = 1.1
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 3.8, 7.2)
        scene.rootNode.addChildNode(cameraNode)
    }

    @MainActor
    private func buildEnvironment() {
        // 1. Directional Sunlight with crisp shadows
        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 1350
        sun.color = UIColor(red: 1.0, green: 0.96, blue: 0.89, alpha: 1.0)
        sun.castsShadow = true
        sun.shadowRadius = 3.0
        sun.shadowSampleCount = 8
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.shadowMode = .deferred
        sun.orthographicScale = 36.0
        sun.zNear = 1.0
        sun.zFar = 140.0
        sunLightNode.light = sun
        sunLightNode.position = SCNVector3(24, 42, 16)
        sunLightNode.look(at: SCNVector3(0, 4, -30))
        scene.rootNode.addChildNode(sunLightNode)

        // 2. Soft sky ambient fill light
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 420
        ambient.color = UIColor(red: 0.72, green: 0.83, blue: 0.98, alpha: 1.0)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        // 3. Battlefield ground plane with real friction
        let groundGeo = SCNBox(width: 220, height: 2.0, length: 220, chamferRadius: 0)
        let groundMat = SCNMaterial()
        groundMat.lightingModel = .physicallyBased
        groundMat.diffuse.contents = ProceduralTextures.shared.groundTexture()
        groundMat.diffuse.wrapS = .repeat
        groundMat.diffuse.wrapT = .repeat
        groundMat.diffuse.contentsTransform = SCNMatrix4MakeScale(28, 28, 1)
        groundMat.roughness.contents = 0.92
        groundGeo.materials = [groundMat]

        let groundNode = SCNNode(geometry: groundGeo)
        groundNode.name = "BattlefieldGround"
        groundNode.position = SCNVector3(0, -1.0, -30)
        let groundBody = SCNPhysicsBody(type: .static, shape: SCNPhysicsShape(geometry: groundGeo, options: nil))
        groundBody.friction = 0.85
        groundBody.restitution = 0.10
        groundBody.categoryBitMask = PhysicsCategory.ground.rawValue
        groundBody.collisionBitMask = (PhysicsCategory.block.rawValue | PhysicsCategory.projectile.rawValue | PhysicsCategory.chainLink.rawValue)
        groundNode.physicsBody = groundBody
        scene.rootNode.addChildNode(groundNode)

        // 4. Range marker stone posts every 10m downrange (10m, 20m, 30m) for educational scale!
        let markerMat = SCNMaterial()
        markerMat.diffuse.contents = UIColor(red: 0.86, green: 0.84, blue: 0.78, alpha: 1.0)
        for dist in [10, 20, 30] {
            for side: Float in [-9.5, 9.5] {
                let post = SCNBox(width: 0.35, height: 1.1, length: 0.35, chamferRadius: 0.04)
                post.materials = [markerMat]
                let postNode = SCNNode(geometry: post)
                postNode.position = SCNVector3(side, 0.55, Float(-dist))
                scene.rootNode.addChildNode(postNode)
            }
        }

        // 5. Distant scenic rolling hills along the horizon
        let hillMat = SCNMaterial()
        hillMat.lightingModel = .physicallyBased
        hillMat.diffuse.contents = UIColor(red: 0.22, green: 0.34, blue: 0.20, alpha: 1.0)
        hillMat.roughness.contents = 0.95
        let hillCoords: [(Float, Float, Float, Float)] = [
            (-48, -90, 34, 15),
            (-8, -108, 42, 18),
            (46, -95, 38, 16),
            (-75, -55, 28, 12),
            (72, -62, 30, 13)
        ]
        for (hx, hz, radius, height) in hillCoords {
            let hill = SCNSphere(radius: CGFloat(radius))
            hill.materials = [hillMat]
            let hillNode = SCNNode(geometry: hill)
            hillNode.scale = SCNVector3(1.4, height / radius, 1.0)
            hillNode.position = SCNVector3(hx, -height * 0.35, hz)
            scene.rootNode.addChildNode(hillNode)
        }

        // 6. Wind Pennant Pole near the cannon so player can visually see wind direction & strength
        buildWindPennant()
    }

    @MainActor
    private func buildWindPennant() {
        let pole = SCNCylinder(radius: 0.06, height: 4.5)
        let poleMat = SCNMaterial()
        poleMat.diffuse.contents = UIColor(red: 0.42, green: 0.30, blue: 0.18, alpha: 1.0)
        pole.materials = [poleMat]
        let poleNode = SCNNode(geometry: pole)
        poleNode.position = SCNVector3(-4.2, 2.25, -4.5)
        scene.rootNode.addChildNode(poleNode)

        let flagGeo = SCNBox(width: 1.5, height: 0.48, length: 0.04, chamferRadius: 0.01)
        let flagMat = SCNMaterial()
        flagMat.diffuse.contents = UIColor(red: 0.85, green: 0.22, blue: 0.20, alpha: 1.0)
        flagGeo.materials = [flagMat]
        let flagMesh = SCNNode(geometry: flagGeo)
        flagMesh.position = SCNVector3(0.75, 0, 0)

        windFlagNode.position = SCNVector3(-4.2, 4.2, -4.5)
        windFlagNode.addChildNode(flagMesh)
        scene.rootNode.addChildNode(windFlagNode)
    }

    // MARK: - Level Management
    @MainActor
    func loadLevel(_ level: LevelDefinition) {
        // Clear old structure, physics joints, projectiles, shards, and trails
        clearProjectilesAndTrails()
        clearShatterShards()
        lastAppliedCrackStage.removeAll()
        if let old = builtStructure {
            for behavior in old.physicsBehaviors {
                scene.physicsWorld.removeBehavior(behavior)
            }
            old.rootNode.removeFromParentNode()
        }
        heatmapMaterials.removeAll()
        chainTensionMaterials.removeAll()
        forceOverlay.hideAll()

        currentLevel = level
        windVelocityMS = level.defaultWindMS
        shotsFiredCount = 0
        selectedBlockID = nil
        selectedBlockState = nil

        stateLock.lock()
        pendingImpacts.removeAll()
        lastImpactPointByBlock.removeAll()
        simWindVelocity = level.defaultWindMS
        simSelectedBlockID = nil
        // Scale Inspect Castle orbit distance smoothly so larger castles fit cleanly in view
        simOrbitDistance = Float(24.0 + Double(level.id - 1) * 3.5)
        levelLoadTime = CACurrentMediaTime()
        // Configure structural mechanics engine under lock before exposing new structure to physics thread
        structuralEngine.configure(for: level)
        let built = StructureBuilder.build(level: level, in: scene.physicsWorld)
        builtStructure = built
        stateLock.unlock()

        scene.rootNode.addChildNode(built.rootNode)

        // Pre-allocate reusable heatmap materials per block
        for (id, _) in built.blockNodes {
            let hm = SCNMaterial()
            hm.lightingModel = .physicallyBased
            hm.roughness.contents = 0.55
            hm.metalness.contents = 0.08
            heatmapMaterials[id] = hm
        }
        for (blockID, _) in built.chainLinkNodesByBottomBlock {
            let cm = SCNMaterial()
            cm.lightingModel = .physicallyBased
            cm.metalness.contents = 0.78
            cm.roughness.contents = 0.35
            chainTensionMaterials[blockID] = cm
        }

        // Reset aim neatly onto center structure (oak lintel)
        pitchDegrees = 10.0
        yawDegrees = 0.0
        syncCannonAndPrediction()
        // Re-run raycast once Bullet has synced broadphase AABBs for newly added level bodies
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.syncCannonAndPrediction()
        }
        updateWindFlagVisual()

        applyVisualizationModeToScene()
        structureTelemetry = structuralEngine.summaryTelemetry(shotsFired: 0)
        projectileTelemetry = ProjectileTelemetry(
            projectileType: selectedProjectile,
            launchSpeedMS: muzzleSpeedMS,
            pitchDegrees: pitchDegrees,
            yawDegrees: yawDegrees
        )
        positionCameraImmediately()
    }

    @MainActor
    func resetCurrentLevel() {
        loadLevel(currentLevel)
    }

    // MARK: - Aiming & Controls
    @MainActor
    func adjustAim(deltaPitch: Double, deltaYaw: Double) {
        pitchDegrees = max(0.0, min(45.0, pitchDegrees + deltaPitch))
        yawDegrees = max(-35.0, min(35.0, yawDegrees + deltaYaw))
        syncCannonAndPrediction()
    }

    @MainActor
    func setAim(pitch: Double, yaw: Double) {
        pitchDegrees = max(0.0, min(45.0, pitch))
        yawDegrees = max(-35.0, min(35.0, yaw))
        syncCannonAndPrediction()
    }

    @MainActor
    func setMuzzleSpeed(_ speed: Double) {
        muzzleSpeedMS = max(Self.minMuzzleSpeedMS, min(Self.maxMuzzleSpeedMS, speed))
        syncCannonAndPrediction()
    }

    var muzzlePowerFraction: Double {
        let span = Self.maxMuzzleSpeedMS - Self.minMuzzleSpeedMS
        guard span > 0 else { return 0 }
        return max(0.0, min(1.0, (muzzleSpeedMS - Self.minMuzzleSpeedMS) / span))
    }

    @MainActor
    func setProjectileType(_ type: ProjectileType) {
        selectedProjectile = type
        syncCannonAndPrediction()
    }

    @MainActor
    func setWindX(_ windX: Double) {
        windVelocityMS = SIMD3<Double>(windX, windVelocityMS.y, windVelocityMS.z)
        stateLock.lock()
        simWindVelocity = windVelocityMS
        stateLock.unlock()
        updateWindFlagVisual()
        syncCannonAndPrediction()
    }

    @MainActor
    func setVisualizationMode(_ mode: VisualizationMode) {
        visualizationMode = mode
        stateLock.lock()
        simVisualizationMode = mode
        stateLock.unlock()
        applyVisualizationModeToScene()
    }

    @MainActor
    func setShowForceVectors(_ show: Bool) {
        showForceVectors = show
        stateLock.lock()
        simShowForceVectors = show
        stateLock.unlock()
        if !show {
            forceOverlay.hideAll()
        }
    }

    @MainActor
    func setShowTrajectoryArc(_ show: Bool) {
        showTrajectoryArc = show
        syncCannonAndPrediction()
    }

    @MainActor
    func setShowVacuumComparison(_ show: Bool) {
        showVacuumComparison = show
        syncCannonAndPrediction()
    }

    @MainActor
    func setCameraMode(_ mode: CameraMode) {
        cameraMode = mode
        stateLock.lock()
        simCameraMode = mode
        stateLock.unlock()
    }

    @MainActor
    func setSimulationSpeed(_ speed: Double) {
        simulationSpeed = speed
        isPaused = (speed == 0)
        scene.physicsWorld.speed = CGFloat(speed)
    }

    @MainActor
    func togglePause() {
        isPaused.toggle()
        scene.physicsWorld.speed = isPaused ? 0.0 : CGFloat(max(0.2, simulationSpeed))
    }

    @MainActor
    func orbitCamera(deltaYaw: Float, deltaPitch: Float) {
        stateLock.lock()
        simOrbitYaw += deltaYaw
        simOrbitPitch = max(0.08, min(1.25, simOrbitPitch + deltaPitch))
        stateLock.unlock()
    }

    @MainActor
    func zoomOrbitCamera(deltaDistance: Float) {
        stateLock.lock()
        simOrbitDistance = max(12.0, min(62.0, simOrbitDistance + deltaDistance))
        stateLock.unlock()
    }

    @MainActor
    func selectBlock(withID blockID: String?) {
        selectedBlockID = blockID
        stateLock.lock()
        simSelectedBlockID = blockID
        if let id = blockID {
            selectedBlockState = structuralEngine.states[id]
        } else {
            selectedBlockState = nil
        }
        stateLock.unlock()
    }

    @MainActor
    func handleTap(at point: CGPoint, in scnView: SCNView) {
        let hits = scnView.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
        for hit in hits {
            var current: SCNNode? = hit.node
            while let node = current {
                if let name = node.name, name.hasPrefix("block::") {
                    let blockID = String(name.dropFirst("block::".count))
                    selectBlock(withID: blockID)
                    return
                }
                if let name = node.name, name.hasPrefix("chain::") {
                    let parts = name.split(separator: ":")
                    if parts.count >= 2 {
                        selectBlock(withID: String(parts[1]))
                        return
                    }
                }
                current = node.parent
            }
        }
        // Tapped empty sky/ground dismisses inspector
        selectBlock(withID: nil)
    }

    // MARK: - Firing Real Physics Cannonball
    @MainActor
    func fireCannon() {
        guard cannonRig != nil else { return }
        if isPaused {
            isPaused = false
            scene.physicsWorld.speed = CGFloat(max(0.2, simulationSpeed))
        }

        // Prune very old cannonballs (> 5) to keep performance blazing
        if activeProjectiles.count >= 6 {
            let oldest = activeProjectiles.removeFirst()
            oldest.node.removeFromParentNode()
        }
        clearTrailNodes()

        let type = selectedProjectile
        let origin = cannonRig.muzzleWorldPosition()
        let dir = BallisticsCalculator.launchDirection(pitchDegrees: pitchDegrees, yawDegrees: yawDegrees)
        let launchVelocity = dir * muzzleSpeedMS

        let sphere = SCNSphere(radius: CGFloat(type.radiusMeters))
        sphere.segmentCount = 24
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = type.color
        mat.metalness.contents = (type == .heavyGranite) ? 0.1 : 0.85
        mat.roughness.contents = (type == .heavyGranite) ? 0.85 : 0.30
        sphere.materials = [mat]

        let ballNode = SCNNode(geometry: sphere)
        ballNode.name = "projectile::\(type.rawValue)"
        ballNode.position = SCNVector3(Float(origin.x), Float(origin.y), Float(origin.z))
        ballNode.castsShadow = true

        let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: sphere, options: nil))
        body.mass = CGFloat(type.massKg * PhysicsConstants.simMassScale)
        body.friction = 0.42
        body.rollingFriction = 0.12
        body.restitution = CGFloat(type.restitution)
        // We compute real quadratic air drag ourselves each step, so keep linear damping 0!
        body.damping = 0.0
        body.angularDamping = 0.05
        body.continuousCollisionDetectionThreshold = CGFloat(type.radiusMeters * 0.5)
        body.velocity = SCNVector3(Float(launchVelocity.x), Float(launchVelocity.y), Float(launchVelocity.z))

        body.categoryBitMask = PhysicsCategory.projectile.rawValue
        body.collisionBitMask = (PhysicsCategory.ground.rawValue | PhysicsCategory.block.rawValue | PhysicsCategory.chainLink.rawValue)
        body.contactTestBitMask = (PhysicsCategory.block.rawValue | PhysicsCategory.chainLink.rawValue | PhysicsCategory.ground.rawValue)

        ballNode.physicsBody = body
        scene.rootNode.addChildNode(ballNode)

        let proj = ActiveProjectile(
            id: UUID(),
            node: ballNode,
            type: type,
            launchOrigin: origin,
            launchTime: CACurrentMediaTime()
        )

        stateLock.lock()
        activeProjectiles.append(proj)
        shotsFiredCount += 1
        latestProjectileTelemetry = ProjectileTelemetry(
            projectileType: type,
            launchSpeedMS: muzzleSpeedMS,
            pitchDegrees: pitchDegrees,
            yawDegrees: yawDegrees,
            currentSpeedMS: muzzleSpeedMS,
            altitudeMeters: origin.y,
            distanceTraveledMeters: 0,
            kineticEnergyKJ: 0.5 * type.massKg * muzzleSpeedMS * muzzleSpeedMS / 1000.0,
            momentumKgMS: type.massKg * muzzleSpeedMS,
            dragForceN: simd_length(BallisticsCalculator.aerodynamicDragForce(velocity: launchVelocity, windVelocity: simWindVelocity, projectile: type)),
            flightTimeSeconds: 0,
            peakImpactImpulseNs: 0,
            peakImpactForceKN: 0,
            isInFlight: true
        )
        stateLock.unlock()

        projectileTelemetry = latestProjectileTelemetry
        cannonRig.playFireEffects(in: scene)

        // Tactile artillery recoil feedback
        let haptic = UIImpactFeedbackGenerator(style: .heavy)
        haptic.impactOccurred()
    }

    // MARK: - Internal Helpers
    @MainActor
    private func syncCannonAndPrediction() {
        guard cannonRig != nil else { return }
        cannonRig.updateOrientation(pitchDegrees: pitchDegrees, yawDegrees: yawDegrees)

        stateLock.lock()
        simPitchDegrees = pitchDegrees
        simYawDegrees = yawDegrees
        stateLock.unlock()

        let origin = cannonRig.muzzleWorldPosition()
        let pred = BallisticsCalculator.predictTrajectory(
            origin: origin,
            pitchDegrees: pitchDegrees,
            yawDegrees: yawDegrees,
            muzzleSpeedMS: muzzleSpeedMS,
            projectile: selectedProjectile,
            windVelocity: windVelocityMS
        )
        currentPrediction = pred

        // Analytical ray-OBB intersection along the RK4 ballistic curve for exact, instant target lock
        var impactPt: SIMD3<Double>?
        var impactNorm: SIMD3<Double>?
        var hitsStructure = false
        var targetName: String?

        if let built = builtStructure {
            var targetBoxes: [TrajectoryTargetBox] = []
            targetBoxes.reserveCapacity(built.blockNodes.count)
            for (id, node) in built.blockNodes {
                guard let spec = built.blockSpecs[id] else { continue }
                let rawPres = node.presentation.position
                let p = (rawPres.x == 0 && rawPres.y == 0 && rawPres.z == 0) ? node.position : rawPres
                let qf = node.presentation.simdOrientation
                let qd = simd_quatd(ix: Double(qf.imag.x), iy: Double(qf.imag.y), iz: Double(qf.imag.z), r: Double(qf.real))
                let orient = (qf.length > 0.5) ? qd : simd_quatd(angle: spec.rotationY, axis: SIMD3<Double>(0, 1, 0))
                targetBoxes.append(TrajectoryTargetBox(
                    blockID: id,
                    label: spec.label,
                    position: SIMD3<Double>(Double(p.x), Double(p.y), Double(p.z)),
                    orientation: orient,
                    size: spec.size
                ))
            }

            if let hit = BallisticsCalculator.firstBlockHit(
                along: pred.dragPoints,
                blocks: targetBoxes,
                projectileRadius: selectedProjectile.radiusMeters
            ) {
                impactPt = hit.point
                impactNorm = hit.normal
                hitsStructure = true
                targetName = hit.label
            }
        }
        if impactPt == nil, let last = pred.dragPoints.last {
            impactPt = last.position
            impactNorm = SIMD3<Double>(0, 1, 0)
            hitsStructure = false
            targetName = nil
        }

        aimedTargetLabel = targetName
        cannonRig.updateTrajectoryPreview(
            prediction: pred,
            visible: showTrajectoryArc,
            showVacuumComparison: showVacuumComparison,
            impactPoint: impactPt,
            impactNormal: impactNorm,
            hitsStructure: hitsStructure
        )

        if !projectileTelemetry.isInFlight {
            projectileTelemetry.projectileType = selectedProjectile
            projectileTelemetry.launchSpeedMS = muzzleSpeedMS
            projectileTelemetry.pitchDegrees = pitchDegrees
            projectileTelemetry.yawDegrees = yawDegrees
        }
    }

    @MainActor
    private func updateWindFlagVisual() {
        let speed = hypot(windVelocityMS.x, windVelocityMS.z)
        if speed < 0.25 {
            windFlagNode.scale = SCNVector3(0.45, 1.0, 1.0)
            windFlagNode.eulerAngles = SCNVector3(0, 0, -0.55)
        } else {
            let angleY = Float(atan2(-windVelocityMS.z, windVelocityMS.x))
            let stretch = Float(min(1.6, 0.7 + speed * 0.10))
            windFlagNode.scale = SCNVector3(stretch, 1.0, 1.0)
            windFlagNode.eulerAngles = SCNVector3(0, angleY, 0)
        }
    }

    @MainActor
    private func clearProjectilesAndTrails() {
        stateLock.lock()
        let projs = activeProjectiles
        activeProjectiles.removeAll()
        stateLock.unlock()

        for p in projs {
            p.node.removeFromParentNode()
        }
        clearTrailNodes()
    }

    @MainActor
    private func clearTrailNodes() {
        for t in trailNodes {
            t.removeFromParentNode()
        }
        trailNodes.removeAll()
    }

    @MainActor
    private func clearShatterShards() {
        for s in shatterShardNodes {
            s.removeFromParentNode()
        }
        shatterShardNodes.removeAll()
    }

    /// Replaces a fractured block with dynamic rigid-body rubble shards conserving mass and momentum.
    @MainActor
    private func shatterBlock(
        blockID: String,
        impactPoint: SIMD3<Double>?,
        parentVelocity: SIMD3<Double>,
        parentAngularVelocity: SIMD4<Double>
    ) {
        guard var built = builtStructure,
              let blockNode = built.blockNodes.removeValue(forKey: blockID),
              let spec = built.blockSpecs[blockID] else {
            return
        }

        // Capture live transform before removing the intact block
        let rawPres = blockNode.presentation.position
        let worldPos = (rawPres.x == 0 && rawPres.y == 0 && rawPres.z == 0) ? blockNode.position : rawPres
        let worldOrient = blockNode.presentation.simdOrientation
        let center = SIMD3<Double>(Double(worldPos.x), Double(worldPos.y), Double(worldPos.z))

        // Detach any chain joints connected to the shattered block so chains dangle freely
        if let joints = built.chainJointsByBlockID.removeValue(forKey: blockID) {
            for joint in joints {
                scene.physicsWorld.removeBehavior(joint)
            }
        }

        blockNode.removeFromParentNode()
        builtStructure = built
        if selectedBlockID == blockID {
            selectedBlockID = nil
            selectedBlockState = nil
            stateLock.lock()
            simSelectedBlockID = nil
            stateLock.unlock()
        }

        let parentSimMass = max(0.4, spec.massKg * PhysicsConstants.simMassScale)
        let shardMat = SCNMaterial()
        shardMat.lightingModel = .physicallyBased
        shardMat.diffuse.contents = ProceduralTextures.shared.crackedTexture(for: spec.material, stage: 2)
        shardMat.roughness.contents = 0.85

        let blastOrigin = impactPoint ?? (center + SIMD3<Double>(0, 0, 0.5))

        if spec.material.failureMode == .snapAndSplinter {
            // Realistic wood failure: snap cleanly into 2 broken beam halves along the longest axis
            // plus 4 thin flying oak splinters rather than exploding into stone-like cubes.
            let splitAlongX = spec.size.x >= spec.size.y
            let halfSimMass = max(0.2, parentSimMass * 0.45)

            for side in [-1.0, 1.0] {
                let halfSize = splitAlongX
                    ? SIMD3<Double>(spec.size.x * 0.47, spec.size.y, spec.size.z)
                    : SIMD3<Double>(spec.size.x, spec.size.y * 0.47, spec.size.z)
                let localOffset = splitAlongX
                    ? SIMD3<Float>(Float(side * spec.size.x * 0.255), 0, 0)
                    : SIMD3<Float>(0, Float(side * spec.size.y * 0.255), 0)
                let rotatedOffset = worldOrient.act(localOffset)
                let piecePos = center + SIMD3<Double>(Double(rotatedOffset.x), Double(rotatedOffset.y), Double(rotatedOffset.z))

                let box = SCNBox(
                    width: CGFloat(halfSize.x),
                    height: CGFloat(halfSize.y),
                    length: CGFloat(halfSize.z),
                    chamferRadius: 0.03
                )
                box.materials = [shardMat]
                let pieceNode = SCNNode(geometry: box)
                pieceNode.name = "debris::\(blockID)"
                pieceNode.position = SCNVector3(Float(piecePos.x), Float(piecePos.y), Float(piecePos.z))
                pieceNode.simdOrientation = worldOrient
                pieceNode.castsShadow = true

                let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: box, options: nil))
                body.mass = CGFloat(halfSimMass)
                body.friction = CGFloat(spec.material.frictionCoefficient)
                body.restitution = CGFloat(spec.material.restitution)
                body.damping = 0.03
                body.angularDamping = 0.05
                body.categoryBitMask = PhysicsCategory.block.rawValue
                body.collisionBitMask = (PhysicsCategory.ground.rawValue | PhysicsCategory.block.rawValue | PhysicsCategory.projectile.rawValue)

                // Beam halves hinge/sag and kick back naturally rather than blasting radially like stone
                let kickDir = SIMD3<Double>(side * 1.4, -0.6, -2.6)
                let pieceVel = parentVelocity + kickDir
                body.velocity = SCNVector3(Float(pieceVel.x), Float(pieceVel.y), Float(pieceVel.z))
                body.angularVelocity = SCNVector4(0, 0, Float(side * -1.0), 2.8)
                pieceNode.physicsBody = body

                scene.rootNode.addChildNode(pieceNode)
                shatterShardNodes.append(pieceNode)
            }

            // Spawn 4 thin elongated oak splinters peeling off the break seam
            for sIdx in 0..<4 {
                let angle = Double(sIdx) * (.pi * 0.5) + 0.4
                let splinterBox = SCNBox(
                    width: splitAlongX ? 0.95 : 0.14,
                    height: splitAlongX ? 0.14 : 0.95,
                    length: 0.16,
                    chamferRadius: 0.015
                )
                splinterBox.materials = [shardMat]
                let splinterNode = SCNNode(geometry: splinterBox)
                splinterNode.name = "debris::\(blockID)_splinter"
                let spPos = blastOrigin + SIMD3<Double>(cos(angle) * 0.35, sin(angle) * 0.35, 0.1)
                splinterNode.position = SCNVector3(Float(spPos.x), Float(spPos.y), Float(spPos.z))
                splinterNode.castsShadow = true

                let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: splinterBox, options: nil))
                body.mass = 0.08
                body.friction = 0.45
                body.restitution = 0.25
                body.categoryBitMask = PhysicsCategory.block.rawValue
                body.collisionBitMask = (PhysicsCategory.ground.rawValue | PhysicsCategory.block.rawValue)
                let sv = parentVelocity + SIMD3<Double>(cos(angle) * 5.2, 2.8 + Double(sIdx) * 0.6, -4.5)
                body.velocity = SCNVector3(Float(sv.x), Float(sv.y), Float(sv.z))
                body.angularVelocity = SCNVector4(Float(sin(angle)), Float(cos(angle)), 1.0, 6.5)
                splinterNode.physicsBody = body

                scene.rootNode.addChildNode(splinterNode)
                shatterShardNodes.append(splinterNode)
            }
        } else {
            // Brittle masonry shatter (2×2×2 chunks) or heavy cast-iron split
            let (nx, ny, nz) = spec.material.shatterGrid
            let shardCount = max(1, nx * ny * nz)
            let shardSize = SIMD3<Double>(
                spec.size.x / Double(nx),
                spec.size.y / Double(ny),
                spec.size.z / Double(nz)
            )
            let shardSimMass = max(0.08, parentSimMass / Double(shardCount))

            for ix in 0..<nx {
                for iy in 0..<ny {
                    for iz in 0..<nz {
                        let fracX = (Double(ix) + 0.5) / Double(nx) - 0.5
                        let fracY = (Double(iy) + 0.5) / Double(ny) - 0.5
                        let fracZ = (Double(iz) + 0.5) / Double(nz) - 0.5
                        let localOffset = SIMD3<Float>(
                            Float(fracX * spec.size.x),
                            Float(fracY * spec.size.y),
                            Float(fracZ * spec.size.z)
                        )
                        let rotatedOffset = worldOrient.act(localOffset)
                        let shardPos = center + SIMD3<Double>(Double(rotatedOffset.x), Double(rotatedOffset.y), Double(rotatedOffset.z))

                        let box = SCNBox(
                            width: CGFloat(shardSize.x * 0.88),
                            height: CGFloat(shardSize.y * 0.88),
                            length: CGFloat(shardSize.z * 0.88),
                            chamferRadius: 0.03
                        )
                        box.materials = [shardMat]

                        let shardNode = SCNNode(geometry: box)
                        shardNode.name = "debris::\(blockID)"
                        shardNode.position = SCNVector3(Float(shardPos.x), Float(shardPos.y), Float(shardPos.z))
                        shardNode.simdOrientation = worldOrient
                        shardNode.castsShadow = true

                        let body = SCNPhysicsBody(
                            type: .dynamic,
                            shape: SCNPhysicsShape(geometry: box, options: nil)
                        )
                        body.mass = CGFloat(shardSimMass)
                        body.friction = CGFloat(spec.material.frictionCoefficient)
                        body.restitution = CGFloat(min(0.28, spec.material.restitution + 0.08))
                        body.damping = 0.03
                        body.angularDamping = 0.06
                        body.categoryBitMask = PhysicsCategory.block.rawValue
                        body.collisionBitMask = (PhysicsCategory.ground.rawValue | PhysicsCategory.block.rawValue | PhysicsCategory.projectile.rawValue)

                        let awayRaw = shardPos - blastOrigin
                        let awayDir = simd_length(awayRaw) > 0.05 ? simd_normalize(awayRaw) : SIMD3<Double>(fracX, fracY + 0.4, -0.8)
                        let burstSpeed = 3.2 + 2.6 * spec.material.brittleness
                        let shardVel = parentVelocity + awayDir * burstSpeed + SIMD3<Double>(0, 1.4, 0)
                        body.velocity = SCNVector3(Float(shardVel.x), Float(shardVel.y), Float(shardVel.z))
                        body.angularVelocity = SCNVector4(
                            Float(parentAngularVelocity.x) + Float(fracY * 6.0),
                            Float(parentAngularVelocity.y) + Float(fracX * 6.0),
                            Float(parentAngularVelocity.z) + Float(fracZ * 5.0),
                            3.8
                        )

                        shardNode.physicsBody = body
                        scene.rootNode.addChildNode(shardNode)
                        shatterShardNodes.append(shardNode)
                    }
                }
            }
        }

        // Cap total rubble shards for smooth 60 FPS during massive collapses
        let maxShards = 72
        while shatterShardNodes.count > maxShards {
            shatterShardNodes.removeFirst().removeFromParentNode()
        }

        wakeAllDynamicBlocks()
        spawnImpactDust(at: worldPos, material: spec.material, heavyShatter: true)
    }

    @MainActor
    private func applyVisualizationModeToScene() {
        guard let built = builtStructure else { return }
        let mode = visualizationMode

        stateLock.lock()
        let statesSnapshot = structuralEngine.states
        stateLock.unlock()

        for (id, node) in built.blockNodes {
            guard let box = node.geometry else { continue }
            switch mode {
            case .realistic:
                if let baseMat = built.blockBaseMaterials[id], let st = statesSnapshot[id] {
                    let stage = st.crackStage
                    if lastAppliedCrackStage[id] != stage {
                        lastAppliedCrackStage[id] = stage
                        baseMat.diffuse.contents = ProceduralTextures.shared.crackedTexture(for: st.material, stage: stage)
                    }
                    baseMat.multiply.contents = UIColor.white
                    box.materials = [baseMat]
                }
            case .stressHeatmap, .strainHeatmap:
                if let hm = heatmapMaterials[id], let st = statesSnapshot[id] {
                    let norm = StructuralPhysicsEngine.normalizedHeatmapValue(for: st, mode: mode)
                    let col = EngineeringColorMap.color(forNormalizedValue: norm)
                    hm.diffuse.contents = col
                    // Subtle self-glow on high-stress blocks
                    hm.emission.contents = norm > 0.65 ? col.withAlphaComponent(CGFloat((norm - 0.65) * 0.9)) : UIColor.black
                    box.materials = [hm]
                }
            }
        }

        // Update chain link colors in stress/strain modes to show real-time chain tension!
        for (bottomBlockID, links) in built.chainLinkNodesByBottomBlock {
            guard let st = statesSnapshot[bottomBlockID] else { continue }
            let tensionRatio = min(1.0, st.chainTensionKN / 18.0)
            let linkColor: UIColor
            if mode == .realistic {
                linkColor = UIColor(red: 0.24, green: 0.26, blue: 0.30, alpha: 1.0)
            } else {
                linkColor = EngineeringColorMap.color(forNormalizedValue: pow(tensionRatio, 0.55))
            }
            if let cm = chainTensionMaterials[bottomBlockID] {
                cm.diffuse.contents = linkColor
                for linkContainer in links {
                    linkContainer.childNodes.first?.geometry?.materials = [cm]
                }
            }
        }
    }

    private func positionCameraImmediately() {
        let (pos, lookAt) = computeForwardCannonCamera(pitchDeg: pitchDegrees, yawDeg: yawDegrees)
        cameraNode.position = pos
        cameraNode.look(at: lookAt)
    }

    private func computeForwardCannonCamera(pitchDeg: Double, yawDeg: Double) -> (SCNVector3, SCNVector3) {
        let yawRad = yawDeg * .pi / 180.0
        // Horizontal forward unit vector along cannon yaw
        let fwdX = sin(yawRad)
        let fwdZ = -cos(yawRad)

        // Position directly behind & above cannon breech so barrel is visible in lower center foreground
        let camBack = 7.4
        let camHeight = 3.85 - (pitchDeg / 45.0) * 0.55
        let camPos = SCNVector3(
            Float(-fwdX * camBack),
            Float(camHeight),
            Float(-fwdZ * camBack)
        )

        // Look straight along aim line toward the castle (lifting view gently with barrel pitch)
        let effectivePitchRad = (pitchDeg * 0.52) * .pi / 180.0
        let lookDist = 34.0
        let target = SCNVector3(
            Float(fwdX * lookDist),
            Float(2.2 + sin(effectivePitchRad) * lookDist * 0.58),
            Float(fwdZ * lookDist)
        )
        return (camPos, target)
    }
}

// MARK: - SCNPhysicsContactDelegate (Real Collision Impulses)
extension SiegeSceneController: SCNPhysicsContactDelegate {

    func physicsWorld(_ world: SCNPhysicsWorld, didBegin contact: SCNPhysicsContact) {
        handleContact(contact)
    }

    func physicsWorld(_ world: SCNPhysicsWorld, didUpdate contact: SCNPhysicsContact) {
        // Only record significant secondary impulses during ongoing collisions
        if contact.collisionImpulse > 0.45 {
            handleContact(contact)
        }
    }

    private func handleContact(_ contact: SCNPhysicsContact) {
        let simImpulse = Double(contact.collisionImpulse)
        guard simImpulse > 0.08 else { return }

        // Convert Bullet impulse back to real SI Newton-seconds
        let impulseSI = simImpulse / PhysicsConstants.simMassScale
        let normal = SIMD3<Double>(
            Double(contact.contactNormal.x),
            Double(contact.contactNormal.y),
            Double(contact.contactNormal.z)
        )

        let nameA = contact.nodeA.name ?? ""
        let nameB = contact.nodeB.name ?? ""
        let aIsProj = nameA.hasPrefix("projectile::")
        let bIsProj = nameB.hasPrefix("projectile::")
        let isProjHit = aIsProj || bIsProj

        let hitWorld = SIMD3<Double>(
            Double(contact.contactPoint.x),
            Double(contact.contactPoint.y),
            Double(contact.contactPoint.z)
        )

        var newEvents: [ImpactEvent] = []
        if nameA.hasPrefix("block::") {
            let blockID = String(nameA.dropFirst("block::".count))
            // Localized Hertzian patch for cannonball hit vs larger bearing contact for block-on-block
            let area = isProjHit ? 0.055 : 0.45
            newEvents.append(ImpactEvent(
                blockID: blockID,
                impulseSI_Ns: impulseSI,
                contactNormal: normal,
                contactAreaM2: area,
                isProjectileImpact: isProjHit
            ))
        }
        if nameB.hasPrefix("block::") {
            let blockID = String(nameB.dropFirst("block::".count))
            let area = isProjHit ? 0.055 : 0.45
            newEvents.append(ImpactEvent(
                blockID: blockID,
                impulseSI_Ns: impulseSI,
                contactNormal: -normal,
                contactAreaM2: area,
                isProjectileImpact: isProjHit
            ))
        }

        stateLock.lock()
        pendingImpacts.append(contentsOf: newEvents)
        for ev in newEvents {
            lastImpactPointByBlock[ev.blockID] = hitWorld
        }

        if isProjHit {
            let peakForceKN = (impulseSI / 0.010) / 1000.0
            latestProjectileTelemetry.peakImpactImpulseNs = max(latestProjectileTelemetry.peakImpactImpulseNs, impulseSI)
            latestProjectileTelemetry.peakImpactForceKN = max(latestProjectileTelemetry.peakImpactForceKN, peakForceKN)

            // Mark latest projectile as having impacted so Follow Shot knows when to return
            if !activeProjectiles.isEmpty {
                let lastIdx = activeProjectiles.count - 1
                if !activeProjectiles[lastIdx].hasHitStructure && (nameA.hasPrefix("block::") || nameB.hasPrefix("block::") || nameA.hasPrefix("chain::") || nameB.hasPrefix("chain::")) {
                    activeProjectiles[lastIdx].hasHitStructure = true
                    activeProjectiles[lastIdx].impactTime = CACurrentMediaTime()
                }
            }
        }
        stateLock.unlock()

        // Wake all stacked dynamic blocks on any cannonball hit so undermined upper courses
        // immediately react to gravity instead of staying asleep in Bullet.
        if isProjHit && (nameA.hasPrefix("block::") || nameB.hasPrefix("block::") || nameA.hasPrefix("chain::") || nameB.hasPrefix("chain::")) {
            wakeAllDynamicBlocks()
        }

        // Spawn material-matched chips/splinters/dust on cannonball hits for crisp hit confirmation
        if isProjHit && impulseSI > 140.0 {
            let hitPoint = contact.contactPoint
            let hitBlockID = newEvents.first?.blockID
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let mat = hitBlockID.flatMap { self.builtStructure?.blockSpecs[$0]?.material } ?? .limestone
                self.spawnImpactDust(at: hitPoint, material: mat, heavyShatter: false)
                if let bID = hitBlockID {
                    self.flashHitBlock(bID)
                }
            }
        }
    }

    @MainActor
    private func flashHitBlock(_ blockID: String) {
        guard let node = builtStructure?.blockNodes[blockID],
              let mat = node.geometry?.firstMaterial else { return }
        let originalEmission = mat.emission.contents
        mat.emission.contents = UIColor(red: 1.0, green: 0.75, blue: 0.28, alpha: 0.55)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            mat.emission.contents = originalEmission ?? UIColor.black
        }
    }

    private func wakeAllDynamicBlocks() {
        guard let built = builtStructure else { return }
        for (id, node) in built.blockNodes {
            guard let spec = built.blockSpecs[id], !spec.isStaticAnchor,
                  let body = node.physicsBody else { continue }
            if body.allowsResting {
                body.allowsResting = false
                body.applyForce(SCNVector3(0, -0.01, 0), asImpulse: true)
            }
        }
    }

    @MainActor
    private func spawnImpactDust(at point: SCNVector3, material: BlockMaterial = .limestone, heavyShatter: Bool = false) {
        let dustNode = SCNNode()
        dustNode.position = point
        let particles = SCNParticleSystem()
        particles.particleImage = ProceduralTextures.shared.smokePuffTexture()
        particles.birthRate = heavyShatter ? 220 : 140
        particles.emissionDuration = heavyShatter ? 0.14 : 0.10
        particles.loops = false
        particles.particleLifeSpan = heavyShatter ? 0.85 : 0.65
        particles.particleLifeSpanVariation = 0.25
        particles.particleSize = (material == .oakTimber && !heavyShatter) ? 0.16 : (heavyShatter ? 0.34 : 0.24)
        particles.particleVelocity = heavyShatter ? 5.6 : 4.8
        particles.particleVelocityVariation = 2.2
        particles.spreadingAngle = 160
        particles.acceleration = SCNVector3(0, material == .oakTimber ? -7.5 : -2.5, 0)
        particles.particleColor = material.impactParticleColor
        particles.isLightingEnabled = false
        dustNode.addParticleSystem(particles)
        scene.rootNode.addChildNode(dustNode)

        dustNode.runAction(SCNAction.sequence([
            SCNAction.wait(duration: 1.4),
            SCNAction.removeFromParentNode()
        ]))

        let haptic = UIImpactFeedbackGenerator(style: heavyShatter ? .heavy : .medium)
        haptic.impactOccurred()
    }
}

// MARK: - SCNSceneRendererDelegate (Per-Frame Real Drag, Stress/Strain, Force Vectors & Camera)
extension SiegeSceneController: SCNSceneRendererDelegate {

    func renderer(_ renderer: SCNSceneRenderer, didSimulatePhysicsAtTime time: TimeInterval) {
        let dt = lastPhysicsTime == 0 ? PhysicsConstants.fixedTimeStep : min(0.05, max(1e-4, time - lastPhysicsTime))
        lastPhysicsTime = time

        stateLock.lock()
        let wind = simWindVelocity
        let mode = simVisualizationMode
        let showVectors = simShowForceVectors
        let selectedID = simSelectedBlockID
        let camMode = simCameraMode
        let pitchDeg = simPitchDegrees
        let yawDeg = simYawDegrees
        let orbitYaw = simOrbitYaw
        let orbitPitch = simOrbitPitch
        let orbitDist = simOrbitDistance
        let impacts = pendingImpacts
        pendingImpacts.removeAll()
        stateLock.unlock()

        // 1. Apply real quadratic aerodynamic drag & wind to airborne cannonballs
        var activeBallPos: SIMD3<Double>?
        var activeBallVel: SIMD3<Double>?
        var activeBallDrag: SIMD3<Double>?
        var latestBallHasImpacted = false
        var latestBallImpactAge: Double = 0

        stateLock.lock()
        for i in 0..<activeProjectiles.count {
            let proj = activeProjectiles[i]
            guard let body = proj.node.physicsBody else { continue }
            let presPos = proj.node.presentation.position
            let pos = SIMD3<Double>(Double(presPos.x), Double(presPos.y), Double(presPos.z))
            let vel = SIMD3<Double>(Double(body.velocity.x), Double(body.velocity.y), Double(body.velocity.z))
            let speed = simd_length(vel)

            // Apply aerodynamic drag F_d = -0.5 * ρ * Cd * A * |v_rel| * v_rel (scaled to Bullet mass units)
            let dragForceSI = BallisticsCalculator.aerodynamicDragForce(
                velocity: vel,
                windVelocity: wind,
                projectile: proj.type
            )
            if pos.y > proj.type.radiusMeters + 0.05 && speed > 0.2 {
                let dragSim = dragForceSI * PhysicsConstants.simMassScale
                body.applyForce(SCNVector3(Float(dragSim.x), Float(dragSim.y), Float(dragSim.z)), asImpulse: false)
            }

            // Track newest projectile telemetry
            if i == activeProjectiles.count - 1 {
                activeBallPos = pos
                activeBallVel = vel
                activeBallDrag = dragForceSI
                latestBallHasImpacted = proj.hasHitStructure
                if let impT = proj.impactTime {
                    latestBallImpactAge = CACurrentMediaTime() - impT
                }

                let dist = hypot(pos.x - proj.launchOrigin.x, pos.z - proj.launchOrigin.z)
                latestProjectileTelemetry.currentSpeedMS = speed
                latestProjectileTelemetry.altitudeMeters = max(0, pos.y)
                latestProjectileTelemetry.distanceTraveledMeters = dist
                latestProjectileTelemetry.kineticEnergyKJ = 0.5 * proj.type.massKg * speed * speed / 1000.0
                latestProjectileTelemetry.momentumKgMS = proj.type.massKg * speed
                latestProjectileTelemetry.dragForceN = simd_length(dragForceSI)
                latestProjectileTelemetry.flightTimeSeconds = max(0, CACurrentMediaTime() - proj.launchTime)
                latestProjectileTelemetry.isInFlight = speed > 1.2 && pos.y > 0.2

                // Drop subtle flight trail dot every 3 frames while airborne
                activeProjectiles[i].trailCounter += 1
                if activeProjectiles[i].trailCounter % 3 == 0 && speed > 4.0 && pos.y > 0.35 {
                    let dropPos = SCNVector3(Float(pos.x), Float(pos.y), Float(pos.z))
                    DispatchQueue.main.async { [weak self] in
                        self?.appendTrailDot(at: dropPos)
                    }
                }
            }
        }
        stateLock.unlock()

        // 2. Step structural stress/strain engine using live SceneKit presentation transforms
        stateLock.lock()
        let activeBuilt = builtStructure
        let loadAge = CACurrentMediaTime() - levelLoadTime
        stateLock.unlock()

        if let built = activeBuilt {
            var snapshots: [BlockKinematicSnapshot] = []
            snapshots.reserveCapacity(built.blockNodes.count)

            let allowDisplacementTracking = loadAge > 0.65
            for (id, node) in built.blockNodes {
                guard let spec = built.blockSpecs[id] else { continue }
                let rawPres = node.presentation.position
                let presPos = (rawPres.x == 0 && rawPres.y == 0 && rawPres.z == 0) ? node.position : rawPres
                let vel = node.physicsBody?.velocity ?? SCNVector3Zero
                let angVel = node.physicsBody?.angularVelocity ?? SCNVector4Zero
                snapshots.append(BlockKinematicSnapshot(
                    blockID: id,
                    position: SIMD3<Double>(Double(presPos.x), Double(presPos.y), Double(presPos.z)),
                    initialPosition: spec.position,
                    linearVelocity: SIMD3<Double>(Double(vel.x), Double(vel.y), Double(vel.z)),
                    angularVelocity: SIMD3<Double>(Double(angVel.x), Double(angVel.y), Double(angVel.z)),
                    isStatic: spec.isStaticAnchor || !allowDisplacementTracking
                ))
            }

            stateLock.lock()
            for imp in impacts {
                structuralEngine.recordImpact(imp)
            }
            structuralEngine.step(snapshots: snapshots, dt: dt)
            let shatterIDs = structuralEngine.consumePendingShatters()
            var shatterPayloads: [(String, SIMD3<Double>?, SIMD3<Double>, SIMD4<Double>)] = []
            for sID in shatterIDs {
                let impactPt = lastImpactPointByBlock[sID]
                let snap = snapshots.first(where: { $0.blockID == sID })
                let vel = snap?.linearVelocity ?? .zero
                let rawAng = built.blockNodes[sID]?.physicsBody?.angularVelocity ?? SCNVector4Zero
                let ang = SIMD4<Double>(Double(rawAng.x), Double(rawAng.y), Double(rawAng.z), Double(rawAng.w))
                shatterPayloads.append((sID, impactPt, vel, ang))
            }
            let statesCopy = structuralEngine.states
            let summary = structuralEngine.summaryTelemetry(shotsFired: shotsFiredCount)
            let projTelem = latestProjectileTelemetry
            stateLock.unlock()

            if !shatterPayloads.isEmpty {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    for (sID, pt, vel, ang) in shatterPayloads {
                        self.shatterBlock(blockID: sID, impactPoint: pt, parentVelocity: vel, parentAngularVelocity: ang)
                    }
                }
            }

            // 3. Update 3D Force Vector Overlay
            if showVectors || selectedID != nil {
                forceOverlay.beginFrame()
                for snap in snapshots {
                    guard let st = statesCopy[snap.blockID] else { continue }
                    let isSelected = (snap.blockID == selectedID)
                    guard showVectors || isSelected else { continue }

                    let forceScale = 1.0 / 6_500.0 // ~6.5 kN per meter of arrow length
                    // Gravity arrow (down)
                    if isSelected || st.isChained || st.speedMS > 0.4 {
                        forceOverlay.drawArrow(
                            origin: snap.position,
                            vector: st.gravityForceN,
                            visualLength: simd_length(st.gravityForceN) * forceScale,
                            kind: .gravity
                        )
                    }
                    // Normal support reaction (up)
                    if simd_length(st.normalReactionForceN) > 800 && (isSelected || st.staticCompressiveStressMPa > 0.04) {
                        forceOverlay.drawArrow(
                            origin: snap.position + SIMD3<Double>(0.22, 0, 0),
                            vector: st.normalReactionForceN,
                            visualLength: simd_length(st.normalReactionForceN) * forceScale,
                            kind: .normalReaction
                        )
                    }
                    // Kinetic friction arrow (opposes sliding)
                    if simd_length(st.frictionForceN) > 400 {
                        forceOverlay.drawArrow(
                            origin: snap.position - SIMD3<Double>(0, st.dimensions.y * 0.42, 0),
                            vector: st.frictionForceN,
                            visualLength: simd_length(st.frictionForceN) * forceScale * 1.6,
                            kind: .friction
                        )
                    }
                    // Chain tension arrow (up along chain)
                    if st.isChained && st.chainTensionKN > 0.5 {
                        forceOverlay.drawArrow(
                            origin: snap.position + SIMD3<Double>(0, st.dimensions.y * 0.48, 0),
                            vector: st.chainTensionVectorN,
                            visualLength: (st.chainTensionKN / 5.0) + 0.65,
                            kind: .chainTension
                        )
                    }
                    // Recent collision impact impulse arrow!
                    let impMag = simd_length(st.lastImpactImpulseVectorNs)
                    if impMag > 80.0 {
                        forceOverlay.drawArrow(
                            origin: snap.position,
                            vector: st.lastImpactImpulseVectorNs,
                            visualLength: (impMag / 500.0) + 0.7,
                            kind: .impactImpulse
                        )
                    }
                }

                // Projectile velocity & air drag vectors
                if showVectors, let bPos = activeBallPos, let bVel = activeBallVel, simd_length(bVel) > 1.5 {
                    forceOverlay.drawArrow(
                        origin: bPos,
                        vector: bVel,
                        visualLength: simd_length(bVel) * 0.08,
                        kind: .projectileVelocity
                    )
                    if let bDrag = activeBallDrag, simd_length(bDrag) > 5.0 {
                        forceOverlay.drawArrow(
                            origin: bPos,
                            vector: bDrag,
                            visualLength: min(3.0, simd_length(bDrag) / 35.0 + 0.5),
                            kind: .aerodynamicDrag
                        )
                    }
                }
                forceOverlay.endFrame()
            }

            // 4. Smoothly update camera according to active CameraMode
            updateCameraTransform(
                mode: camMode,
                pitchDeg: pitchDeg,
                yawDeg: yawDeg,
                orbitYaw: orbitYaw,
                orbitPitch: orbitPitch,
                orbitDistance: orbitDist,
                activeBallPos: activeBallPos,
                ballHasImpacted: latestBallHasImpacted,
                impactAge: latestBallImpactAge
            )

            // 5. Publish telemetry & update crack / heatmap materials on MainActor (~15 Hz)
            if time - lastHUDPublishTime >= 0.065 {
                lastHUDPublishTime = time
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.structureTelemetry = summary
                    self.projectileTelemetry = projTelem
                    if let sel = self.selectedBlockID {
                        self.selectedBlockState = statesCopy[sel]
                    }
                    self.applyVisualizationModeToScene()
                }
            }
        }
    }

    @MainActor
    private func appendTrailDot(at pos: SCNVector3) {
        if trailNodes.count > 90 {
            trailNodes.removeFirst().removeFromParentNode()
        }
        let dot = SCNSphere(radius: 0.11)
        dot.segmentCount = 8
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = UIColor(red: 1.0, green: 0.65, blue: 0.15, alpha: 0.85)
        dot.materials = [mat]
        let node = SCNNode(geometry: dot)
        node.position = pos
        scene.rootNode.addChildNode(node)
        trailNodes.append(node)
    }

    private func updateCameraTransform(
        mode: CameraMode,
        pitchDeg: Double,
        yawDeg: Double,
        orbitYaw: Float,
        orbitPitch: Float,
        orbitDistance: Float,
        activeBallPos: SIMD3<Double>?,
        ballHasImpacted: Bool,
        impactAge: Double
    ) {
        let targetPos: SCNVector3
        let lookTarget: SCNVector3

        switch mode {
        case .cannonForward:
            (targetPos, lookTarget) = computeForwardCannonCamera(pitchDeg: pitchDeg, yawDeg: yawDeg)

        case .followShot:
            if let bp = activeBallPos, (!ballHasImpacted || impactAge < 2.2) {
                targetPos = SCNVector3(
                    Float(bp.x) * 0.7 + 4.5,
                    Float(max(2.6, bp.y + 2.8)),
                    Float(bp.z) + 10.5
                )
                lookTarget = SCNVector3(Float(bp.x), Float(max(1.2, bp.y)), Float(bp.z - 4.0))
            } else {
                (targetPos, lookTarget) = computeForwardCannonCamera(pitchDeg: pitchDeg, yawDeg: yawDeg)
            }

        case .freeOrbit:
            let center = SCNVector3(0, 6.2, -34.0)
            let cx = center.x + orbitDistance * cos(orbitPitch) * sin(orbitYaw)
            let cy = center.y + orbitDistance * sin(orbitPitch)
            let cz = center.z + orbitDistance * cos(orbitPitch) * cos(orbitYaw)
            targetPos = SCNVector3(cx, max(1.8, cy), cz)
            lookTarget = center
        }

        // Smooth exponential interpolation so camera glides naturally without jitter
        let lerp: Float = 0.14
        let cur = cameraNode.position
        cameraNode.position = SCNVector3(
            cur.x + (targetPos.x - cur.x) * lerp,
            cur.y + (targetPos.y - cur.y) * lerp,
            cur.z + (targetPos.z - cur.z) * lerp
        )
        cameraNode.look(at: lookTarget)
    }
}
