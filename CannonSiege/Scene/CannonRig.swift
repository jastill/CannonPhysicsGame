import SceneKit
import simd
import UIKit

/// 3D siege artillery cannon rig with wheeled wooden carriage, yaw traverse, pitch elevation,
/// barrel recoil animation, muzzle flash/smoke VFX, and 3D ballistic trajectory arc preview.
@MainActor
final class CannonRig {
    let rootNode = SCNNode()
    let yawNode = SCNNode()
    let pitchNode = SCNNode()
    let barrelGroupNode = SCNNode()
    let muzzleMarkerNode = SCNNode()

    private let muzzleLightNode = SCNNode()
    private let trajectoryContainerNode = SCNNode()
    private let impactMarkerNode = SCNNode()
    private let impactRingMaterial = SCNMaterial()
    private var dragDotNodes: [SCNNode] = []
    private var vacuumDotNodes: [SCNNode] = []

    /// Current aim angles in degrees.
    private(set) var pitchDegrees: Double = 10.0
    private(set) var yawDegrees: Double = 0.0

    /// World position of the cannon emplacement.
    static let basePosition = SCNVector3(0, 0, 0)
    static let trunnionHeight: Float = 1.45
    static let barrelLength: Float = 3.2

    init() {
        rootNode.name = "CannonRig"
        rootNode.position = Self.basePosition
        buildCarriageAndBarrel()
        buildTrajectoryDots()
        updateOrientation(pitchDegrees: pitchDegrees, yawDegrees: yawDegrees)
    }

    private func buildCarriageAndBarrel() {
        // Yaw pivot rotates the whole wheeled carriage left/right
        yawNode.position = SCNVector3(0, 0, 0)
        rootNode.addChildNode(yawNode)

        // Materials
        let oakMat = SCNMaterial()
        oakMat.lightingModel = .physicallyBased
        oakMat.diffuse.contents = ProceduralTextures.shared.diffuseTexture(for: .oakTimber)
        oakMat.roughness.contents = 0.78

        let ironMat = SCNMaterial()
        ironMat.lightingModel = .physicallyBased
        ironMat.diffuse.contents = UIColor(red: 0.16, green: 0.17, blue: 0.20, alpha: 1.0)
        ironMat.metalness.contents = 0.85
        ironMat.roughness.contents = 0.35

        let bronzeMat = SCNMaterial()
        bronzeMat.lightingModel = .physicallyBased
        bronzeMat.diffuse.contents = UIColor(red: 0.32, green: 0.29, blue: 0.24, alpha: 1.0)
        bronzeMat.metalness.contents = 0.78
        bronzeMat.roughness.contents = 0.32

        let brassRingMat = SCNMaterial()
        brassRingMat.lightingModel = .physicallyBased
        brassRingMat.diffuse.contents = UIColor(red: 0.72, green: 0.56, blue: 0.26, alpha: 1.0)
        brassRingMat.metalness.contents = 0.88
        brassRingMat.roughness.contents = 0.25

        // Wooden carriage cheeks (left & right)
        for xSide: Float in [-0.72, 0.72] {
            let cheek = SCNBox(width: 0.24, height: 0.85, length: 2.8, chamferRadius: 0.04)
            cheek.materials = [oakMat]
            let cheekNode = SCNNode(geometry: cheek)
            cheekNode.position = SCNVector3(xSide, 1.02, 0.25)
            yawNode.addChildNode(cheekNode)

            // Heavy spoked artillery wheels
            let wheelHub = SCNNode()
            wheelHub.position = SCNVector3(xSide * 1.38, 0.72, -0.35)

            let rim = SCNTorus(ringRadius: 0.68, pipeRadius: 0.09)
            rim.materials = [ironMat]
            let rimNode = SCNNode(geometry: rim)
            rimNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            wheelHub.addChildNode(rimNode)

            let woodTire = SCNTorus(ringRadius: 0.58, pipeRadius: 0.07)
            woodTire.materials = [oakMat]
            let woodTireNode = SCNNode(geometry: woodTire)
            woodTireNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            wheelHub.addChildNode(woodTireNode)

            // 6 wooden spokes
            for s in 0..<6 {
                let spoke = SCNCylinder(radius: 0.045, height: 1.15)
                spoke.materials = [oakMat]
                let spokeNode = SCNNode(geometry: spoke)
                spokeNode.eulerAngles = SCNVector3(Float(s) * Float.pi / 6.0, 0, 0)
                wheelHub.addChildNode(spokeNode)
            }

            let hubCap = SCNCylinder(radius: 0.16, height: 0.30)
            hubCap.materials = [ironMat]
            let hubCapNode = SCNNode(geometry: hubCap)
            hubCapNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            wheelHub.addChildNode(hubCapNode)

            yawNode.addChildNode(wheelHub)
        }

        // Cross transom & rear trail beam
        let transom = SCNBox(width: 1.55, height: 0.35, length: 0.8, chamferRadius: 0.04)
        transom.materials = [oakMat]
        let transomNode = SCNNode(geometry: transom)
        transomNode.position = SCNVector3(0, 0.82, -0.25)
        yawNode.addChildNode(transomNode)

        let trail = SCNBox(width: 1.15, height: 0.28, length: 1.3, chamferRadius: 0.04)
        trail.materials = [oakMat]
        let trailNode = SCNNode(geometry: trail)
        trailNode.position = SCNVector3(0, 0.45, 1.45)
        trailNode.eulerAngles = SCNVector3(0.28, 0, 0)
        yawNode.addChildNode(trailNode)

        // Iron axle
        let axle = SCNCylinder(radius: 0.09, height: 2.3)
        axle.materials = [ironMat]
        let axleNode = SCNNode(geometry: axle)
        axleNode.position = SCNVector3(0, 0.72, -0.35)
        axleNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        yawNode.addChildNode(axleNode)

        // Pitch pivot sits at trunnions
        pitchNode.position = SCNVector3(0, Self.trunnionHeight, -0.2)
        yawNode.addChildNode(pitchNode)

        // Recoil barrel assembly
        pitchNode.addChildNode(barrelGroupNode)

        // Main tapered siege barrel (oriented along -Z)
        let barrel = SCNCone(topRadius: 0.34, bottomRadius: 0.48, height: CGFloat(Self.barrelLength))
        barrel.radialSegmentCount = 28
        barrel.materials = [bronzeMat]
        let barrelNode = SCNNode(geometry: barrel)
        // SCNCone has top at +Y, bottom at -Y. Rotating -pi/2 around X points top toward -Z (forward downrange!).
        barrelNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        barrelNode.position = SCNVector3(0, 0, -0.65)
        barrelGroupNode.addChildNode(barrelNode)

        // Cascabel breech knob at the rear (+Z)
        let breech = SCNSphere(radius: 0.48)
        breech.materials = [bronzeMat]
        let breechNode = SCNNode(geometry: breech)
        breechNode.position = SCNVector3(0, 0, 0.92)
        barrelGroupNode.addChildNode(breechNode)

        let knob = SCNSphere(radius: 0.22)
        knob.materials = [brassRingMat]
        let knobNode = SCNNode(geometry: knob)
        knobNode.position = SCNVector3(0, 0, 1.46)
        barrelGroupNode.addChildNode(knobNode)

        // Decorative brass reinforcing rings along the barrel
        for (zPos, radius): (Float, CGFloat) in [(0.55, 0.48), (-0.45, 0.43), (-1.55, 0.38), (-2.18, 0.39)] {
            let ring = SCNTorus(ringRadius: radius, pipeRadius: 0.045)
            ring.materials = [brassRingMat]
            let ringNode = SCNNode(geometry: ring)
            ringNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            ringNode.position = SCNVector3(0, 0, zPos)
            barrelGroupNode.addChildNode(ringNode)
        }

        // Dark recessed bore opening at muzzle
        let bore = SCNCylinder(radius: 0.27, height: 0.12)
        let boreMat = SCNMaterial()
        boreMat.diffuse.contents = UIColor.black
        bore.materials = [boreMat]
        let boreNode = SCNNode(geometry: bore)
        boreNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        boreNode.position = SCNVector3(0, 0, -2.23)
        barrelGroupNode.addChildNode(boreNode)

        // Trunnion pins
        let trunnion = SCNCylinder(radius: 0.12, height: 1.75)
        trunnion.materials = [ironMat]
        let trunnionNode = SCNNode(geometry: trunnion)
        trunnionNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        barrelGroupNode.addChildNode(trunnionNode)

        // Muzzle exit point (in front of barrel lip)
        muzzleMarkerNode.position = SCNVector3(0, 0, -2.55)
        barrelGroupNode.addChildNode(muzzleMarkerNode)

        // Dynamic muzzle flash point light (normally off)
        let flashLight = SCNLight()
        flashLight.type = .omni
        flashLight.color = UIColor(red: 1.0, green: 0.72, blue: 0.28, alpha: 1.0)
        flashLight.intensity = 0
        flashLight.attenuationEndDistance = 16
        muzzleLightNode.light = flashLight
        muzzleLightNode.position = SCNVector3(0, 0, -2.7)
        barrelGroupNode.addChildNode(muzzleLightNode)
    }

    private func buildTrajectoryDots() {
        trajectoryContainerNode.name = "BallisticArcPreview"
        rootNode.addChildNode(trajectoryContainerNode)

        let dragMat = SCNMaterial()
        dragMat.lightingModel = .constant
        dragMat.diffuse.contents = UIColor(red: 0.18, green: 0.90, blue: 1.0, alpha: 0.92)

        let vacMat = SCNMaterial()
        vacMat.lightingModel = .constant
        vacMat.diffuse.contents = UIColor(white: 1.0, alpha: 0.34)

        for i in 0..<42 {
            let radius: CGFloat = i % 3 == 0 ? 0.14 : 0.095
            let sphere = SCNSphere(radius: radius)
            sphere.segmentCount = 10
            sphere.materials = [dragMat]
            let node = SCNNode(geometry: sphere)
            node.isHidden = true
            trajectoryContainerNode.addChildNode(node)
            dragDotNodes.append(node)
        }

        for _ in 0..<36 {
            let sphere = SCNSphere(radius: 0.065)
            sphere.segmentCount = 8
            sphere.materials = [vacMat]
            let node = SCNNode(geometry: sphere)
            node.isHidden = true
            trajectoryContainerNode.addChildNode(node)
            vacuumDotNodes.append(node)
        }

        // 3D Impact Target Reticle Ring projected flush onto the exact block/ground hit point
        impactRingMaterial.lightingModel = .constant
        impactRingMaterial.diffuse.contents = UIColor(red: 1.0, green: 0.76, blue: 0.12, alpha: 0.98)
        impactRingMaterial.readsFromDepthBuffer = false

        let outerRing = SCNTorus(ringRadius: 0.64, pipeRadius: 0.075)
        outerRing.ringSegmentCount = 28
        outerRing.materials = [impactRingMaterial]
        let outerRingNode = SCNNode(geometry: outerRing)
        outerRingNode.renderingOrder = 200
        impactMarkerNode.addChildNode(outerRingNode)

        let centerPip = SCNSphere(radius: 0.15)
        centerPip.materials = [impactRingMaterial]
        let pipNode = SCNNode(geometry: centerPip)
        pipNode.renderingOrder = 200
        impactMarkerNode.addChildNode(pipNode)

        impactMarkerNode.isHidden = true
        trajectoryContainerNode.addChildNode(impactMarkerNode)
    }

    /// Updates cannon elevation (pitch: 0..45°) and traverse (yaw: -35..35°).
    func updateOrientation(pitchDegrees: Double, yawDegrees: Double) {
        self.pitchDegrees = max(0.0, min(45.0, pitchDegrees))
        self.yawDegrees = max(-35.0, min(35.0, yawDegrees))

        // Positive yawDegrees = aim RIGHT (+X), which is a negative rotation around SceneKit +Y axis
        yawNode.eulerAngles = SCNVector3(0, Float(-self.yawDegrees * .pi / 180.0), 0)
        // Positive pitchDegrees = aim UP (+Y), which is a positive rotation around local +X axis (since barrel points along -Z)
        pitchNode.eulerAngles = SCNVector3(Float(self.pitchDegrees * .pi / 180.0), 0, 0)
    }

    /// Exact world-space launch origin at the muzzle mouth.
    func muzzleWorldPosition() -> SIMD3<Double> {
        let pos = muzzleMarkerNode.worldPosition
        return SIMD3<Double>(Double(pos.x), Double(pos.y), Double(pos.z))
    }

    /// Plays recoil animation, muzzle flash, and smoke puff when firing.
    func playFireEffects(in scene: SCNScene) {
        barrelGroupNode.removeAction(forKey: "recoil")
        let kickBack = SCNAction.move(to: SCNVector3(0, 0, 0.52), duration: 0.055)
        kickBack.timingMode = .easeOut
        let returnFwd = SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.36)
        returnFwd.timingMode = .easeInEaseOut
        barrelGroupNode.runAction(SCNAction.sequence([kickBack, returnFwd]), forKey: "recoil")

        // Muzzle light flash
        muzzleLightNode.light?.intensity = 2800
        let fadeOut = SCNAction.customAction(duration: 0.16) { node, elapsed in
            let frac = max(0, 1.0 - elapsed / 0.16)
            node.light?.intensity = CGFloat(2800.0 * frac)
        }
        muzzleLightNode.runAction(fadeOut)

        // Subtle, fast-clearing muzzle wisp ring (keeps forward sightline crystal clear)
        let smokeNode = SCNNode()
        smokeNode.position = muzzleMarkerNode.worldPosition

        let smoke = SCNParticleSystem()
        smoke.particleImage = ProceduralTextures.shared.smokePuffTexture()
        smoke.emitterShape = SCNTorus(ringRadius: 0.34, pipeRadius: 0.05)
        smoke.birthLocation = .surface
        smoke.birthRate = 70
        smoke.emissionDuration = 0.08
        smoke.loops = false
        smoke.particleLifeSpan = 0.42
        smoke.particleLifeSpanVariation = 0.12
        smoke.particleSize = 0.18
        smoke.particleSizeVariation = 0.07
        smoke.particleVelocity = 2.4
        smoke.particleVelocityVariation = 1.1
        smoke.spreadingAngle = 75
        // Buoyant upward & lateral drift immediately clears the center sightline
        smoke.acceleration = SCNVector3(1.6, 4.4, 0.0)
        smoke.particleColor = UIColor(white: 0.90, alpha: 0.28)
        smoke.particleColorVariation = SCNVector4(0.05, 0.05, 0.05, 0.06)
        smoke.emittingDirection = SCNVector3(
            Float(sin(yawDegrees * .pi / 180.0)) * 0.4,
            0.85,
            Float(-cos(yawDegrees * .pi / 180.0)) * 0.4
        )
        smoke.isLightingEnabled = false
        smoke.blendMode = .alpha

        let fadeAnim = CAKeyframeAnimation()
        fadeAnim.values = [0.30, 0.18, 0.0]
        fadeAnim.keyTimes = [0.0, 0.45, 1.0]
        let sizeAnim = CAKeyframeAnimation()
        sizeAnim.values = [0.7, 1.25, 1.65]
        sizeAnim.keyTimes = [0.0, 0.5, 1.0]
        smoke.propertyControllers = [
            .opacity: SCNParticlePropertyController(animation: fadeAnim),
            .size: SCNParticlePropertyController(animation: sizeAnim)
        ]

        // Brief crisp muzzle sparks for punchy feedback without obscuring target
        let sparks = SCNParticleSystem()
        sparks.particleImage = ProceduralTextures.shared.smokePuffTexture()
        sparks.birthRate = 95
        sparks.emissionDuration = 0.06
        sparks.loops = false
        sparks.particleLifeSpan = 0.18
        sparks.particleLifeSpanVariation = 0.06
        sparks.particleSize = 0.055
        sparks.particleVelocity = 6.5
        sparks.particleVelocityVariation = 2.5
        sparks.spreadingAngle = 55
        sparks.acceleration = SCNVector3(0, -6.0, 0)
        sparks.particleColor = UIColor(red: 1.0, green: 0.78, blue: 0.28, alpha: 0.92)
        sparks.emittingDirection = SCNVector3(
            Float(sin(yawDegrees * .pi / 180.0)),
            Float(sin(pitchDegrees * .pi / 180.0)) + 0.1,
            Float(-cos(yawDegrees * .pi / 180.0))
        )
        sparks.isLightingEnabled = false
        sparks.blendMode = .additive

        smokeNode.addParticleSystem(smoke)
        smokeNode.addParticleSystem(sparks)
        scene.rootNode.addChildNode(smokeNode)

        smokeNode.runAction(SCNAction.sequence([
            SCNAction.wait(duration: 0.8),
            SCNAction.removeFromParentNode()
        ]))
    }

    /// Updates the 3D ballistic trajectory arc dots and projects the 3D Impact Target Ring
    /// onto the exact surface point where the cannonball will strike.
    func updateTrajectoryPreview(
        prediction: BallisticPrediction?,
        visible: Bool,
        showVacuumComparison: Bool,
        impactPoint: SIMD3<Double>? = nil,
        impactNormal: SIMD3<Double>? = nil,
        hitsStructure: Bool = false
    ) {
        trajectoryContainerNode.isHidden = !visible
        guard visible, let pred = prediction else {
            impactMarkerNode.isHidden = true
            return
        }

        // Truncate trajectory points cleanly at the predicted impact point
        let dragPts: [TrajectoryPoint]
        if let hitPt = impactPoint {
            let hitDistSq = simd_distance_squared(pred.dragPoints.first?.position ?? .zero, hitPt)
            dragPts = pred.dragPoints.filter { pt in
                simd_distance_squared(pred.dragPoints.first?.position ?? .zero, pt.position) <= hitDistSq + 0.5
            }
        } else {
            dragPts = pred.dragPoints
        }

        let dragStep = max(1, dragPts.count / max(1, dragDotNodes.count))
        for (idx, dot) in dragDotNodes.enumerated() {
            let sampleIndex = (idx + 1) * dragStep
            if sampleIndex < dragPts.count {
                let p = dragPts[sampleIndex].position
                dot.position = SCNVector3(Float(p.x), Float(p.y), Float(p.z))
                dot.isHidden = false
            } else {
                dot.isHidden = true
            }
        }

        let vacPts = pred.vacuumPoints
        let vacStep = max(1, vacPts.count / max(1, vacuumDotNodes.count))
        for (idx, dot) in vacuumDotNodes.enumerated() {
            if !showVacuumComparison {
                dot.isHidden = true
                continue
            }
            let sampleIndex = (idx + 1) * vacStep
            if sampleIndex < vacPts.count {
                let p = vacPts[sampleIndex].position
                dot.position = SCNVector3(Float(p.x), Float(p.y), Float(p.z))
                dot.isHidden = false
            } else {
                dot.isHidden = true
            }
        }

        if let hitPt = impactPoint {
            let n = impactNormal ?? SIMD3<Double>(0, 1, 0)
            let nNorm = simd_length(n) > 1e-4 ? simd_normalize(n) : SIMD3<Double>(0, 1, 0)
            let offsetPt = hitPt + nNorm * 0.08
            impactMarkerNode.simdPosition = SIMD3<Float>(Float(offsetPt.x), Float(offsetPt.y), Float(offsetPt.z))
            impactMarkerNode.simdOrientation = simd_quatf(
                from: SIMD3<Float>(0, 1, 0),
                to: SIMD3<Float>(Float(nNorm.x), Float(nNorm.y), Float(nNorm.z))
            )
            // Bright amber-orange when locked directly onto a castle block/chain; subtle cyan on ground
            impactRingMaterial.diffuse.contents = hitsStructure
                ? UIColor(red: 1.0, green: 0.76, blue: 0.14, alpha: 0.96)
                : UIColor(red: 0.25, green: 0.88, blue: 1.0, alpha: 0.65)
            impactMarkerNode.scale = hitsStructure ? SCNVector3(1.1, 1.1, 1.1) : SCNVector3(0.85, 0.85, 0.85)
            impactMarkerNode.isHidden = false
        } else {
            impactMarkerNode.isHidden = true
        }
    }
}
