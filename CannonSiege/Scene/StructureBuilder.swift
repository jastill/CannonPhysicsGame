import SceneKit
import simd
import UIKit

/// Collision bitmasks ensuring clean rigid-body interactions and zero self-colliding chain jitter.
struct PhysicsCategory: OptionSet {
    let rawValue: Int

    static let ground     = PhysicsCategory(rawValue: 1 << 0)
    static let block      = PhysicsCategory(rawValue: 1 << 1)
    static let projectile = PhysicsCategory(rawValue: 1 << 2)
    static let chainLink  = PhysicsCategory(rawValue: 1 << 3)
}

/// Runtime references to a built castle/fort structure in SceneKit.
struct BuiltStructure {
    let rootNode: SCNNode
    var blockNodes: [String: SCNNode]
    let blockSpecs: [String: BlockSpec]
    let blockBaseMaterials: [String: SCNMaterial]
    let chainLinkNodesByBottomBlock: [String: [SCNNode]]
    var chainJointsByBlockID: [String: [SCNPhysicsBehavior]]
    var physicsBehaviors: [SCNPhysicsBehavior]
}

/// Constructs castle/fort blocks with realistic physics properties and real articulated multi-link chains.
@MainActor
enum StructureBuilder {

    static func build(level: LevelDefinition, in physicsWorld: SCNPhysicsWorld) -> BuiltStructure {
        let structureRoot = SCNNode()
        structureRoot.name = "CastleStructure_\(level.id)"

        var blockNodes: [String: SCNNode] = [:]
        var blockSpecs: [String: BlockSpec] = [:]
        var blockBaseMaterials: [String: SCNMaterial] = [:]
        var chainLinkNodesByBottomBlock: [String: [SCNNode]] = [:]
        var chainJointsByBlockID: [String: [SCNPhysicsBehavior]] = [:]
        var behaviors: [SCNPhysicsBehavior] = []

        // 1. Build all castle blocks
        for spec in level.blocks {
            let box = SCNBox(
                width: CGFloat(spec.size.x),
                height: CGFloat(spec.size.y),
                length: CGFloat(spec.size.z),
                chamferRadius: 0.045
            )

            let mat = makeRealisticMaterial(for: spec.material, size: spec.size)
            box.materials = [mat]

            let node = SCNNode(geometry: box)
            node.name = "block::\(spec.id)"
            node.position = SCNVector3(Float(spec.position.x), Float(spec.position.y), Float(spec.position.z))
            node.eulerAngles = SCNVector3(0, Float(spec.rotationY), 0)
            node.castsShadow = true

            // Physics body with real friction, restitution, and scaled mass
            let shape = SCNPhysicsShape(
                geometry: SCNBox(
                    width: CGFloat(spec.size.x),
                    height: CGFloat(spec.size.y),
                    length: CGFloat(spec.size.z),
                    chamferRadius: 0.0
                ),
                options: [.collisionMargin: 0.01]
            )

            let bodyType: SCNPhysicsBodyType = spec.isStaticAnchor ? .static : .dynamic
            let body = SCNPhysicsBody(type: bodyType, shape: shape)

            if !spec.isStaticAnchor {
                body.mass = CGFloat(max(0.4, spec.massKg * PhysicsConstants.simMassScale))
                body.friction = CGFloat(spec.material.frictionCoefficient)
                body.rollingFriction = 0.14
                body.restitution = CGFloat(spec.material.restitution)
                body.damping = spec.isChained ? 0.012 : 0.02
                body.angularDamping = spec.isChained ? 0.025 : 0.05
                body.allowsResting = !spec.isChained
            } else {
                body.friction = CGFloat(spec.material.frictionCoefficient)
                body.restitution = CGFloat(spec.material.restitution)
            }

            body.categoryBitMask = PhysicsCategory.block.rawValue
            body.collisionBitMask = (PhysicsCategory.ground.rawValue | PhysicsCategory.block.rawValue | PhysicsCategory.projectile.rawValue)
            body.contactTestBitMask = (PhysicsCategory.projectile.rawValue | PhysicsCategory.block.rawValue | PhysicsCategory.ground.rawValue)

            node.physicsBody = body

            // Add small decorative forged iron eye-rings on chained blocks
            if spec.isChained {
                addAnchorRing(to: node, at: SCNVector3(0, Float(spec.size.y * 0.5), 0))
            }

            structureRoot.addChildNode(node)
            blockNodes[spec.id] = node
            blockSpecs[spec.id] = spec
            blockBaseMaterials[spec.id] = mat
        }

        // 2. Build articulated multi-link physics chains with SCNPhysicsBallSocketJoint
        for chain in level.chains {
            guard let bottomNode = blockNodes[chain.bottomBlockID],
                  let bottomBody = bottomNode.physicsBody,
                  let bottomSpec = blockSpecs[chain.bottomBlockID] else {
                continue
            }

            let topNode: SCNNode?
            let topBody: SCNPhysicsBody
            let topAnchorLocal: SCNVector3
            let topWorldPos: SIMD3<Double>

            if let topID = chain.topBlockID,
               let tNode = blockNodes[topID],
               let tBody = tNode.physicsBody,
               let tSpec = blockSpecs[topID] {
                topNode = tNode
                topBody = tBody
                topAnchorLocal = SCNVector3(Float(chain.topAnchor.x), Float(chain.topAnchor.y), Float(chain.topAnchor.z))
                topWorldPos = tSpec.position + chain.topAnchor
            } else {
                // Static invisible world hook
                let hookNode = SCNNode()
                hookNode.position = SCNVector3(Float(chain.topAnchor.x), Float(chain.topAnchor.y), Float(chain.topAnchor.z))
                hookNode.physicsBody = SCNPhysicsBody(type: .static, shape: nil)
                structureRoot.addChildNode(hookNode)
                topNode = hookNode
                topBody = hookNode.physicsBody!
                topAnchorLocal = SCNVector3Zero
                topWorldPos = chain.topAnchor
            }

            if let tNode = topNode {
                addAnchorRing(to: tNode, at: topAnchorLocal)
            }

            let bottomWorldPos = bottomSpec.position + chain.bottomAnchorLocal
            let delta = bottomWorldPos - topWorldPos
            let totalLength = simd_length(delta)
            guard totalLength > 0.2 else { continue }

            let linkCount = max(2, chain.linkCount)
            let segLen = totalLength / Double(linkCount)
            let dir = simd_normalize(delta)

            // Orientation mapping local -Y axis along `dir` (so +segLen/2 is top end, -segLen/2 is bottom end)
            let baseQuat = simd_quatf(
                from: SIMD3<Float>(0, -1, 0),
                to: SIMD3<Float>(Float(dir.x), Float(dir.y), Float(dir.z))
            )

            // Keep link mass proportional to the suspended block for crisp, non-stretching pendulum motion
            let linkSimMass = max(0.22, min(1.2, Double(bottomBody.mass) * 0.12))

            var prevBody = topBody
            var prevAnchorLocal = topAnchorLocal
            var createdLinks: [SCNNode] = []

            for i in 0..<linkCount {
                let frac = (Double(i) + 0.5) / Double(linkCount)
                let centerPos = topWorldPos + delta * frac

                let linkNode = makeChainLinkNode(length: segLen, alternateTwist: i % 2 == 1)
                linkNode.name = "chain::\(chain.bottomBlockID)::\(chain.id)_\(i)"
                linkNode.position = SCNVector3(Float(centerPos.x), Float(centerPos.y), Float(centerPos.z))
                linkNode.simdOrientation = baseQuat

                let linkShape = SCNPhysicsShape(
                    geometry: SCNCapsule(capRadius: 0.08, height: CGFloat(segLen)),
                    options: nil
                )
                let linkBody = SCNPhysicsBody(type: .dynamic, shape: linkShape)
                linkBody.mass = CGFloat(linkSimMass)
                linkBody.friction = 0.4
                linkBody.restitution = 0.18
                linkBody.damping = 0.015
                linkBody.angularDamping = 0.03
                linkBody.allowsResting = false

                // Links collide with projectiles & ground, NOT with neighboring links or castle blocks
                // so chains hang cleanly, rock naturally, and never snag or explode.
                linkBody.categoryBitMask = PhysicsCategory.chainLink.rawValue
                linkBody.collisionBitMask = (PhysicsCategory.ground.rawValue | PhysicsCategory.projectile.rawValue)
                linkBody.contactTestBitMask = PhysicsCategory.projectile.rawValue

                linkNode.physicsBody = linkBody
                structureRoot.addChildNode(linkNode)
                createdLinks.append(linkNode)

                let topEndLocal = SCNVector3(0, Float(segLen * 0.5), 0)
                let joint = SCNPhysicsBallSocketJoint(
                    bodyA: prevBody,
                    anchorA: prevAnchorLocal,
                    bodyB: linkBody,
                    anchorB: topEndLocal
                )
                physicsWorld.addBehavior(joint)
                behaviors.append(joint)

                prevBody = linkBody
                prevAnchorLocal = SCNVector3(0, Float(-segLen * 0.5), 0)
            }

            // Connect final chain link to the suspended block
            let bottomAnchor = SCNVector3(
                Float(chain.bottomAnchorLocal.x),
                Float(chain.bottomAnchorLocal.y),
                Float(chain.bottomAnchorLocal.z)
            )
            let finalJoint = SCNPhysicsBallSocketJoint(
                bodyA: prevBody,
                anchorA: prevAnchorLocal,
                bodyB: bottomBody,
                anchorB: bottomAnchor
            )
            physicsWorld.addBehavior(finalJoint)
            behaviors.append(finalJoint)
            chainJointsByBlockID[chain.bottomBlockID, default: []].append(finalJoint)
            if let topID = chain.topBlockID, let firstJoint = behaviors.dropLast(createdLinks.count).last {
                chainJointsByBlockID[topID, default: []].append(firstJoint)
            }

            chainLinkNodesByBottomBlock[chain.bottomBlockID, default: []].append(contentsOf: createdLinks)
        }

        return BuiltStructure(
            rootNode: structureRoot,
            blockNodes: blockNodes,
            blockSpecs: blockSpecs,
            blockBaseMaterials: blockBaseMaterials,
            chainLinkNodesByBottomBlock: chainLinkNodesByBottomBlock,
            chainJointsByBlockID: chainJointsByBlockID,
            physicsBehaviors: behaviors
        )
    }

    private static func makeRealisticMaterial(for material: BlockMaterial, size: SIMD3<Double>) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = ProceduralTextures.shared.diffuseTexture(for: material)
        mat.diffuse.wrapS = .repeat
        mat.diffuse.wrapT = .repeat

        // Scale texture tiling slightly by block size so long lintels don't stretch
        let sx = Float(max(1.0, size.x / 2.2))
        let sy = Float(max(1.0, size.y / 2.0))
        mat.diffuse.contentsTransform = SCNMatrix4MakeScale(sx, sy, 1.0)

        switch material {
        case .castIron:
            mat.metalness.contents = 0.82
            mat.roughness.contents = 0.36
        case .oakTimber:
            mat.metalness.contents = 0.04
            mat.roughness.contents = 0.82
        case .granite, .reinforcedStone:
            mat.metalness.contents = 0.12
            mat.roughness.contents = 0.72
        case .limestone, .brick:
            mat.metalness.contents = 0.02
            mat.roughness.contents = 0.88
        }
        return mat
    }

    /// Creates a forged iron interlocking oval chain link node aligned along local Y.
    private static func makeChainLinkNode(length: Double, alternateTwist: Bool) -> SCNNode {
        let container = SCNNode()

        let ironMat = SCNMaterial()
        ironMat.lightingModel = .physicallyBased
        ironMat.diffuse.contents = UIColor(red: 0.24, green: 0.26, blue: 0.30, alpha: 1.0)
        ironMat.metalness.contents = 0.88
        ironMat.roughness.contents = 0.32

        // Stretched torus visually forms an unmistakable forged oval chain link
        let radius = CGFloat(max(0.11, length * 0.30))
        let torus = SCNTorus(ringRadius: radius, pipeRadius: 0.042)
        torus.ringSegmentCount = 18
        torus.pipeSegmentCount = 10
        torus.materials = [ironMat]

        let visual = SCNNode(geometry: torus)
        // Rotate torus into vertical plane (XY or YZ alternating 90° like real chain links!)
        visual.eulerAngles = SCNVector3(Float.pi / 2, alternateTwist ? Float.pi / 2 : 0, 0)
        visual.scale = SCNVector3(0.75, 1.0, Float(length / (Double(radius) * 1.95)))
        visual.castsShadow = true
        container.addChildNode(visual)

        return container
    }

    private static func addAnchorRing(to parent: SCNNode, at position: SCNVector3) {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        mat.diffuse.contents = UIColor(red: 0.18, green: 0.19, blue: 0.22, alpha: 1.0)
        mat.metalness.contents = 0.9
        mat.roughness.contents = 0.3

        let ring = SCNTorus(ringRadius: 0.16, pipeRadius: 0.045)
        ring.materials = [mat]
        let ringNode = SCNNode(geometry: ring)
        ringNode.position = position
        ringNode.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        parent.addChildNode(ringNode)
    }
}
