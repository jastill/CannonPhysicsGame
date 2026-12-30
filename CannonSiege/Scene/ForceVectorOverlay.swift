import SceneKit
import simd
import UIKit

/// Visualizes real-time 3D physics vectors (Gravity, Normal Reaction, Friction, Impact Impulse,
/// Chain Tension, Projectile Velocity & Aerodynamic Drag) using a pooled set of 3D arrow nodes.
final class ForceVectorOverlay {
    let rootNode = SCNNode()

    private struct ArrowSlot {
        let node: SCNNode
        let shaft: SCNNode
        let head: SCNNode
        let material: SCNMaterial
    }

    private var slots: [ArrowSlot] = []
    private var usedCount: Int = 0
    private let maxArrows: Int = 160

    enum VectorKind {
        case gravity
        case normalReaction
        case friction
        case impactImpulse
        case chainTension
        case projectileVelocity
        case aerodynamicDrag

        var color: UIColor {
            switch self {
            case .gravity:            return UIColor(red: 0.25, green: 0.56, blue: 1.0, alpha: 0.92)
            case .normalReaction:     return UIColor(red: 0.18, green: 0.88, blue: 0.45, alpha: 0.92)
            case .friction:           return UIColor(red: 1.0, green: 0.62, blue: 0.12, alpha: 0.95)
            case .impactImpulse:      return UIColor(red: 1.0, green: 0.92, blue: 0.18, alpha: 1.0)
            case .chainTension:       return UIColor(red: 0.88, green: 0.26, blue: 0.96, alpha: 0.95)
            case .projectileVelocity: return UIColor(red: 0.15, green: 0.92, blue: 1.0, alpha: 0.95)
            case .aerodynamicDrag:    return UIColor(red: 1.0, green: 0.24, blue: 0.28, alpha: 0.95)
            }
        }
    }

    init() {
        rootNode.name = "ForceVectorOverlay"
        for _ in 0..<maxArrows {
            let slot = makeArrowSlot()
            slot.node.isHidden = true
            rootNode.addChildNode(slot.node)
            slots.append(slot)
        }
    }

    private func makeArrowSlot() -> ArrowSlot {
        let container = SCNNode()
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = UIColor.yellow
        mat.readsFromDepthBuffer = true

        // Unit shaft along +Y from 0..1
        let shaftGeo = SCNCylinder(radius: 0.055, height: 1.0)
        shaftGeo.radialSegmentCount = 8
        shaftGeo.materials = [mat]
        let shaftNode = SCNNode(geometry: shaftGeo)
        shaftNode.position = SCNVector3(0, 0.5, 0)
        container.addChildNode(shaftNode)

        // Cone arrowhead along +Y
        let headGeo = SCNCone(topRadius: 0.0, bottomRadius: 0.15, height: 0.38)
        headGeo.radialSegmentCount = 10
        headGeo.materials = [mat]
        let headNode = SCNNode(geometry: headGeo)
        headNode.position = SCNVector3(0, 1.15, 0)
        container.addChildNode(headNode)

        return ArrowSlot(node: container, shaft: shaftNode, head: headNode, material: mat)
    }

    func beginFrame() {
        usedCount = 0
    }

    /// Places a 3D arrow starting at `origin` pointing in `direction` with visual length `length` (meters).
    func drawArrow(
        origin: SIMD3<Double>,
        vector: SIMD3<Double>,
        visualLength: Double,
        kind: VectorKind
    ) {
        guard usedCount < slots.count else { return }
        let mag = simd_length(vector)
        guard mag > 1e-5, visualLength > 0.15 else { return }

        let clampedLength = min(4.8, max(0.35, visualLength))
        let dir = simd_normalize(vector)
        let dirF = SIMD3<Float>(Float(dir.x), Float(dir.y), Float(dir.z))

        let slot = slots[usedCount]
        usedCount += 1

        slot.node.isHidden = false
        slot.node.simdPosition = SIMD3<Float>(Float(origin.x), Float(origin.y), Float(origin.z))
        slot.node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: dirF)

        let shaftLen = max(0.15, Float(clampedLength) - 0.35)
        slot.shaft.scale = SCNVector3(1.0, shaftLen, 1.0)
        slot.shaft.position = SCNVector3(0, shaftLen * 0.5, 0)
        slot.head.position = SCNVector3(0, shaftLen + 0.18, 0)
        slot.material.diffuse.contents = kind.color
    }

    func endFrame() {
        for idx in usedCount..<slots.count {
            slots[idx].node.isHidden = true
        }
    }

    func hideAll() {
        for slot in slots {
            slot.node.isHidden = true
        }
        usedCount = 0
    }
}
