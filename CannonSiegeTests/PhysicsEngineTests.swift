import XCTest
import simd
@testable import CannonSiege

final class PhysicsEngineTests: XCTestCase {

    // MARK: - Ballistics Verification
    func testVacuumRangeMatchesAnalyticalFormula() {
        // Ideal range from ground y=0 at 45° with v0 = 40 m/s: R = v0² * sin(2θ) / g
        let v0 = 40.0
        let expectedRange = (v0 * v0) / PhysicsConstants.gravity
        let pred = BallisticsCalculator.predictTrajectory(
            origin: SIMD3<Double>(0, 0.001, 0),
            pitchDegrees: 45.0,
            yawDegrees: 0.0,
            muzzleSpeedMS: v0,
            projectile: .castIron,
            windVelocity: .zero,
            stepDt: 0.01,
            maxTime: 10.0
        )

        XCTAssertEqual(pred.vacuumRangeMeters, expectedRange, accuracy: 0.5, "RK4 vacuum range should match analytical R = v0^2 / g")
        XCTAssertLessThan(pred.estimatedRangeMeters, pred.vacuumRangeMeters, "Aerodynamic drag must reduce horizontal range compared to vacuum")
    }

    func testHollowBallAffectedMoreByAirDragThanDenseSteel() {
        let predSteel = BallisticsCalculator.predictTrajectory(
            origin: SIMD3<Double>(0, 2.0, 0),
            pitchDegrees: 25.0,
            yawDegrees: 0.0,
            muzzleSpeedMS: 45.0,
            projectile: .denseSteel,
            windVelocity: .zero
        )
        let predHollow = BallisticsCalculator.predictTrajectory(
            origin: SIMD3<Double>(0, 2.0, 0),
            pitchDegrees: 25.0,
            yawDegrees: 0.0,
            muzzleSpeedMS: 45.0,
            projectile: .hollowPractice,
            windVelocity: .zero
        )

        XCTAssertGreaterThan(predSteel.estimatedRangeMeters, predHollow.estimatedRangeMeters, "Lighter hollow ball should lose more speed to air drag")
    }

    func testCrosswindDeflectsProjectileLaterally() {
        let pred = BallisticsCalculator.predictTrajectory(
            origin: SIMD3<Double>(0, 2.0, 0),
            pitchDegrees: 20.0,
            yawDegrees: 0.0,
            muzzleSpeedMS: 40.0,
            projectile: .hollowPractice,
            windVelocity: SIMD3<Double>(10.0, 0.0, 0.0)
        )
        let landingX = pred.dragPoints.last?.position.x ?? 0.0
        XCTAssertGreaterThan(landingX, 0.5, "Positive +X crosswind must deflect projectile toward +X")
    }

    // MARK: - Structural Stress & Strain Verification
    func testOverburdenStressIncreasesTowardBaseOfTower() {
        let engine = StructuralPhysicsEngine()
        let level = LevelDefinition.allLevels[0] // Stone Watchtower
        engine.configure(for: level)

        guard let bottomPier = engine.states["LCol_0"],
              let topPier = engine.states["LCol_2"] else {
            XCTFail("Expected LCol_0 and LCol_2 in Level 1")
            return
        }

        XCTAssertGreaterThan(
            bottomPier.staticCompressiveStressMPa,
            topPier.staticCompressiveStressMPa,
            "Base granite pier must bear higher overburden compressive stress than upper tier"
        )
    }

    func testImpactImpulseProducesVonMisesStressAndHookeanStrain() {
        let engine = StructuralPhysicsEngine()
        let level = LevelDefinition.allLevels[0]
        engine.configure(for: level)

        let before = engine.states["MainLintel"]!
        engine.recordImpact(ImpactEvent(
            blockID: "MainLintel",
            impulseSI_Ns: 2200.0,
            contactNormal: SIMD3<Double>(0, 0, -1),
            contactAreaM2: 0.055,
            isProjectileImpact: true
        ))
        let after = engine.states["MainLintel"]!

        XCTAssertGreaterThan(after.vonMisesStressMPa, before.vonMisesStressMPa)
        // Verify Hooke's Law: microstrain = (sigma_MPa / E_GPa) * 1000
        let expectedMicrostrain = (after.vonMisesStressMPa / after.material.youngsModulusGPa) * 1000.0
        XCTAssertEqual(after.microstrain, expectedMicrostrain, accuracy: 0.01)
    }

    func testChainedBlockTensionIncreasesWithPendulumSwingSpeed() {
        let engine = StructuralPhysicsEngine()
        let level = LevelDefinition.allLevels[0] // Has HangingWeight on HoistChain
        engine.configure(for: level)

        let restTension = engine.states["HangingWeight"]?.chainTensionKN ?? 0
        XCTAssertGreaterThan(restTension, 2.5, "Static cast-iron counterweight should load chain with mg (~3.7 kN)")

        // Simulate swinging at 8 m/s at bottom of arc: T = m(g + v^2 / L)
        let movingSnaps = level.blocks.map { spec in
            BlockKinematicSnapshot(
                blockID: spec.id,
                position: spec.position,
                initialPosition: spec.position,
                linearVelocity: spec.id == "HangingWeight" ? SIMD3<Double>(0, 0, -8.0) : .zero,
                angularVelocity: .zero,
                isStatic: spec.isStaticAnchor
            )
        }
        engine.step(snapshots: movingSnaps, dt: 1.0 / 60.0)
        let swingTension = engine.states["HangingWeight"]?.chainTensionKN ?? 0
        XCTAssertGreaterThan(swingTension, restTension * 1.5, "Swinging chained block must increase chain tension via centripetal acceleration v^2/L")
    }

    func testCannonballMomentumTransferCanKnockDownBlocksAndSwingChains() {
        let level = LevelDefinition.allLevels[0]
        let specByID = Dictionary(uniqueKeysWithValues: level.blocks.map { ($0.id, $0) })

        let shot = ProjectileType.castIron
        let vShot = 46.0
        let momentum = shot.massKg * vShot

        guard let brick = specByID["FrontWallTop_1"],
              let pier = specByID["LCol_0"],
              let chained = specByID["HangingWeight"] else {
            XCTFail("Expected standard blocks in Level 1")
            return
        }

        // Inelastic lower-bound post-impact velocity Δv = p / (m_block + m_shot)
        let brickDeltaV = momentum / (brick.massKg + shot.massKg)
        let pierDeltaV = momentum / (pier.massKg + shot.massKg)
        let chainDeltaV = momentum / (chained.massKg + shot.massKg)

        XCTAssertGreaterThan(brickDeltaV, 10.0, "Direct hit must blast brick parapet blocks forcefully")
        XCTAssertGreaterThan(pierDeltaV, 6.0, "Direct hit must shove granite piers to trigger structural collapse")
        XCTAssertGreaterThan(chainDeltaV, 8.0, "Direct hit must whip chained blocks into a wide pendulum swing")
    }

    func testBrittleBrickShattersFasterThanToughGraniteAndDuctileOak() {
        let engine = StructuralPhysicsEngine()
        let level = LevelDefinition.allLevels[0] // Has brick (FrontWallTop_1), granite (LCol_0), oak (MainLintel)
        engine.configure(for: level)

        // Apply one moderate-heavy direct projectile hit (3,000 N·s) to each material
        for blockID in ["FrontWallTop_1", "LCol_0", "MainLintel"] {
            engine.recordImpact(ImpactEvent(
                blockID: blockID,
                impulseSI_Ns: 3000.0,
                contactNormal: SIMD3<Double>(0, 0, -1),
                contactAreaM2: 0.055,
                isProjectileImpact: true
            ))
        }

        let brickDamage = engine.states["FrontWallTop_1"]!.damageFraction
        let graniteDamage = engine.states["LCol_0"]!.damageFraction
        let oakDamage = engine.states["MainLintel"]!.damageFraction

        XCTAssertGreaterThan(brickDamage, graniteDamage, "Brittle brick must accumulate more fracture damage than tough granite")
        XCTAssertGreaterThan(graniteDamage, oakDamage, "Semi-brittle granite must fracture faster than ductile oak timber")

        // Repeated hits on granite pier should progressively weaken and eventually shatter it
        var shattered = false
        for _ in 0..<5 {
            engine.recordImpact(ImpactEvent(
                blockID: "LCol_0",
                impulseSI_Ns: 3600.0,
                contactNormal: SIMD3<Double>(0, 0, -1),
                contactAreaM2: 0.055,
                isProjectileImpact: true
            ))
            let newlyShattered = engine.consumePendingShatters()
            if newlyShattered.contains("LCol_0") {
                shattered = true
                break
            }
        }
        XCTAssertTrue(shattered, "Repeated heavy cannonball hits must eventually shatter a granite pier")
        XCTAssertTrue(engine.states["LCol_0"]!.isShattered)

        // Oak timber uses snapAndSplinter failure mode and snaps after 2–3 solid direct hits (not 14!)
        XCTAssertEqual(BlockMaterial.oakTimber.failureMode, .snapAndSplinter)
        var oakSnapped = false
        for _ in 0..<3 {
            engine.recordImpact(ImpactEvent(
                blockID: "MainLintel",
                impulseSI_Ns: 4200.0,
                contactNormal: SIMD3<Double>(0, 0, -1),
                contactAreaM2: 0.055,
                isProjectileImpact: true
            ))
            if engine.consumePendingShatters().contains("MainLintel") {
                oakSnapped = true
                break
            }
        }
        XCTAssertTrue(oakSnapped, "Oak timber lintel should snap in half after 2–3 heavy direct hits")
    }

    func testAnalyticalTrajectoryTargetLockHitsOakLintelAtDefaultAim() {
        let level = LevelDefinition.allLevels[0]
        let pred = BallisticsCalculator.predictTrajectory(
            origin: SIMD3<Double>(0, 1.89, -2.71),
            pitchDegrees: 10.0,
            yawDegrees: 0.0,
            muzzleSpeedMS: 46.0,
            projectile: .castIron,
            windVelocity: .zero
        )
        let boxes = level.blocks.map {
            TrajectoryTargetBox(
                blockID: $0.id,
                label: $0.label,
                position: $0.position,
                orientation: simd_quatd(angle: $0.rotationY, axis: SIMD3<Double>(0, 1, 0)),
                size: $0.size
            )
        }
        let hit = BallisticsCalculator.firstBlockHit(
            along: pred.dragPoints,
            blocks: boxes,
            projectileRadius: ProjectileType.castIron.radiusMeters
        )
        XCTAssertEqual(hit?.blockID, "MainLintel", "Default aim at 10° / 46 m/s should lock directly onto the Oak Main Lintel")
    }

    // MARK: - Architectural Geometry Sanity Check (Zero Overlapping Blocks!)
    func testAllLevelsHaveZeroInitialBlockInterpenetration() {
        let epsilon = 0.015 // 1.5 cm tolerance for touching faces
        for level in LevelDefinition.allLevels {
            let blocks = level.blocks
            for i in 0..<blocks.count {
                for j in (i + 1)..<blocks.count {
                    let a = blocks[i]
                    let b = blocks[j]
                    let overlapX = (a.size.x + b.size.x) * 0.5 - abs(a.position.x - b.position.x)
                    let overlapY = (a.size.y + b.size.y) * 0.5 - abs(a.position.y - b.position.y)
                    let overlapZ = (a.size.z + b.size.z) * 0.5 - abs(a.position.z - b.position.z)

                    let interpenetrates = overlapX > epsilon && overlapY > epsilon && overlapZ > epsilon
                    XCTAssertFalse(
                        interpenetrates,
                        "Level '\(level.name)' has overlapping blocks \(a.id) and \(b.id) (overlap: \(overlapX), \(overlapY), \(overlapZ))"
                    )
                }
            }
        }
    }

    func testLevelsScaleProgressivelyInSizeAndBlockCount() {
        let levels = LevelDefinition.allLevels
        XCTAssertEqual(levels.count, 5)
        for i in 1..<levels.count {
            XCTAssertGreaterThan(
                levels[i].blocks.count,
                levels[i - 1].blocks.count,
                "Level \(levels[i].id) (\(levels[i].name)) should have more blocks than Level \(levels[i - 1].id)"
            )
            XCTAssertGreaterThanOrEqual(
                levels[i].chains.count,
                levels[i - 1].chains.count,
                "Level \(levels[i].id) should have at least as many chained assemblies as Level \(levels[i - 1].id)"
            )
        }
        XCTAssertGreaterThanOrEqual(levels.last!.blocks.count, 100, "Final Grand Siege Fortress should have 100+ blocks to demolish")
    }
}
