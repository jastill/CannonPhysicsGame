import Foundation
import simd

/// Snapshot of a block's kinematics at a physics frame, passed from SceneKit into the pure structural engine.
struct BlockKinematicSnapshot: Sendable {
    let blockID: String
    let position: SIMD3<Double>
    let initialPosition: SIMD3<Double>
    let linearVelocity: SIMD3<Double>
    let angularVelocity: SIMD3<Double>
    let isStatic: Bool
}

/// Real collision contact impulse event converted into SI units (N·s).
struct ImpactEvent: Sendable {
    let blockID: String
    let impulseSI_Ns: Double
    let contactNormal: SIMD3<Double>
    let contactAreaM2: Double
    let isProjectileImpact: Bool
}

/// Pure, deterministic structural mechanics engine that tracks:
/// - Static overburden compressive stress (σ_static = F_overburden / A)
/// - Dynamic impact stress from real collision impulses (σ_impact = (J / Δt) / A_contact)
/// - Shear stress (τ) from tangential friction & oblique collisions
/// - Von Mises equivalent stress (σ_v = √(σ² + 3τ²))
/// - Hooke's Law elastic strain (ε = σ_v / E, in microstrain με)
/// - Chain pendulum tension (T = m(g·cosθ + v²/L))
/// - Structural damage accumulation & displacement tracking
final class StructuralPhysicsEngine {
    private(set) var states: [String: BlockStressState] = [:]
    private var initialPositions: [String: SIMD3<Double>] = [:]
    private var blockSizes: [String: SIMD3<Double>] = [:]
    private var staticBlockIDs: Set<String> = []
    private var pendingShatterIDs: [String] = []
    private var chainPendulumLengths: [String: Double] = [:]
    private var chainCountsPerBlock: [String: Int] = [:]

    /// Resets the engine for a newly loaded castle/fort level.
    func configure(for level: LevelDefinition) {
        states.removeAll()
        initialPositions.removeAll()
        blockSizes.removeAll()
        staticBlockIDs.removeAll()
        pendingShatterIDs.removeAll()
        chainPendulumLengths.removeAll()
        chainCountsPerBlock.removeAll()

        let specByID = Dictionary(uniqueKeysWithValues: level.blocks.map { ($0.id, $0) })

        for chain in level.chains {
            chainCountsPerBlock[chain.bottomBlockID, default: 0] += 1
            if let bottom = specByID[chain.bottomBlockID] {
                let topWorld: SIMD3<Double>
                if let topID = chain.topBlockID, let topSpec = specByID[topID] {
                    topWorld = topSpec.position + chain.topAnchor
                } else {
                    topWorld = chain.topAnchor
                }
                let bottomWorld = bottom.position + chain.bottomAnchorLocal
                let length = max(0.5, simd_distance(topWorld, bottomWorld))
                chainPendulumLengths[chain.bottomBlockID] = length
            }
        }

        for spec in level.blocks {
            var state = BlockStressState(
                blockID: spec.id,
                label: spec.label,
                material: spec.material,
                dimensions: spec.size,
                massKg: spec.massKg,
                isChained: spec.isChained
            )
            state.gravityForceN = SIMD3<Double>(0, -spec.massKg * PhysicsConstants.gravity, 0)
            states[spec.id] = state
            initialPositions[spec.id] = spec.position
            blockSizes[spec.id] = spec.size
            if spec.isStaticAnchor {
                staticBlockIDs.insert(spec.id)
            }
        }

        // Compute initial resting overburden stress immediately so the castle shows static load on frame 0
        let initialSnapshots = level.blocks.map {
            BlockKinematicSnapshot(
                blockID: $0.id,
                position: $0.position,
                initialPosition: $0.position,
                linearVelocity: .zero,
                angularVelocity: .zero,
                isStatic: $0.isStaticAnchor
            )
        }
        step(snapshots: initialSnapshots, dt: PhysicsConstants.fixedTimeStep)
    }

    /// Registers a real-time collision impulse from SceneKit's contact delegate.
    /// Converts impulse J (N·s) to peak contact force F = J / Δt, normal stress σ, and shear stress τ.
    func recordImpact(_ event: ImpactEvent) {
        guard var state = states[event.blockID] else { return }
        guard event.impulseSI_Ns > 15.0 else { return }

        let dtContact = state.material.contactDurationSeconds
        let peakForceN = event.impulseSI_Ns / dtContact
        let peakForceKN = peakForceN / 1000.0

        // For projectile impacts, use localized Hertzian contact patch (~0.04–0.12 m²);
        // for block-to-block collisions, use fraction of bearing cross-section.
        let effectiveAreaM2 = max(0.035, event.contactAreaM2)

        // Decompose contact normal into vertical (normal compression) vs horizontal (lateral shear)
        let n = simd_length(event.contactNormal) > 1e-5
            ? simd_normalize(event.contactNormal)
            : SIMD3<Double>(0, 0, -1)

        // Normal impact stress along the line of action (MPa = N / m² / 1e6)
        let impactStressMPa = (peakForceN / effectiveAreaM2) / 1e6

        // Tangential shear component via Coulomb friction μ and oblique angle
        let horizontalFraction = hypot(n.x, n.z)
        let shearContributionMPa = impactStressMPa * min(0.85, state.material.frictionCoefficient * (0.35 + 0.65 * horizontalFraction))

        state.dynamicImpactStressMPa = max(state.dynamicImpactStressMPa, impactStressMPa)
        state.shearStressMPa = max(state.shearStressMPa, shearContributionMPa)
        state.peakImpulseNs = max(state.peakImpulseNs, event.impulseSI_Ns)
        state.latestImpactForceKN = max(state.latestImpactForceKN, peakForceKN)
        state.lastImpactImpulseVectorNs = n * event.impulseSI_Ns

        recomputeDerivedMetrics(&state)

        // Cumulative fracture / fatigue damage driven by von Mises stress ratio and material brittleness.
        // Brittle masonry shatters rapidly (brick 1–2 hits, limestone 2, granite 3–4), while fibrous oak timber
        // absorbs impact in bending, splits along the grain, and snaps cleanly in two after ~2–3 direct hits.
        if !staticBlockIDs.contains(event.blockID) && !state.isShattered {
            let baseRatio = state.vonMisesStressMPa / max(0.5, state.material.failureStressMPa)
            // Timber beams struck transversely experience bending moment stress higher than pure axial stress
            let bendingFactor = state.material.failureMode == .snapAndSplinter ? 1.85 : 1.0
            let ratio = baseRatio * bendingFactor
            if ratio > 0.22 {
                let brittlenessFactor = 0.36 + 1.25 * state.material.brittleness
                let impactWeight = event.isProjectileImpact ? 1.0 : 0.35
                let rawDamage = 0.34 * brittlenessFactor * pow(ratio, 1.38) * impactWeight

                let maxPerHit: Double
                if state.material.brittleness >= 0.80 && ratio >= 2.1 {
                    maxPerHit = 1.0
                } else if state.material.failureMode == .snapAndSplinter {
                    // Oak timber splits and snaps across 2–3 solid hits rather than shattering in one tap
                    maxPerHit = 0.48
                } else {
                    maxPerHit = min(0.88, 0.34 + 0.54 * state.material.brittleness)
                }

                let deltaDamage = min(maxPerHit, rawDamage)
                if deltaDamage > 0.03 {
                    state.damageFraction = min(1.0, state.damageFraction + deltaDamage)
                    if event.isProjectileImpact {
                        state.hitCount += 1
                    }
                    if state.damageFraction >= 1.0 {
                        state.isShattered = true
                        state.isDisplaced = true
                        pendingShatterIDs.append(event.blockID)
                    }
                }
            }
        }

        states[event.blockID] = state
    }

    /// Returns and clears block IDs that crossed 100% fracture damage and must shatter into debris.
    func consumePendingShatters() -> [String] {
        guard !pendingShatterIDs.isEmpty else { return [] }
        let ids = pendingShatterIDs
        pendingShatterIDs.removeAll()
        return ids
    }

    /// Advances structural stress, strain, overburden load distribution, friction forces, and chain tension.
    func step(snapshots: [BlockKinematicSnapshot], dt: Double) {
        let clampedDt = max(1e-4, min(0.05, dt))
        let decayFactor = exp(-clampedDt * 2.4)       // Smooth decay of transient impact shockwaves (~0.4s)
        let impulseArrowDecay = exp(-clampedDt * 3.5)

        // 1. Estimate vertical overburden mass resting on each non-chained block
        // A block B above block A contributes its weight (plus its own overburden) when horizontally overlapping.
        let sortedTopDown = snapshots.sorted { $0.position.y > $1.position.y }
        var supportedMassAboveKg: [String: Double] = [:]

        for upper in sortedTopDown {
            guard let upperState = states[upper.blockID],
                  let upperSize = blockSizes[upper.blockID],
                  !upperState.isChained else { continue }

            let upperBottomY = upper.position.y - upperSize.y * 0.5
            let totalUpperMass = upperState.massKg + (supportedMassAboveKg[upper.blockID] ?? 0.0)

            // Find all supporting blocks directly beneath `upper`
            var supporters: [String] = []
            for lower in snapshots where lower.blockID != upper.blockID {
                guard let lowerSize = blockSizes[lower.blockID] else { continue }
                let lowerTopY = lower.position.y + lowerSize.y * 0.5
                let verticalGap = upperBottomY - lowerTopY
                guard verticalGap >= -0.25 && verticalGap <= 0.35 else { continue }

                let dx = abs(upper.position.x - lower.position.x)
                let dz = abs(upper.position.z - lower.position.z)
                let overlapX = (upperSize.x + lowerSize.x) * 0.5 - dx
                let overlapZ = (upperSize.z + lowerSize.z) * 0.5 - dz
                if overlapX > 0.05 && overlapZ > 0.05 {
                    supporters.append(lower.blockID)
                }
            }

            if !supporters.isEmpty {
                let share = totalUpperMass / Double(supporters.count)
                for sID in supporters {
                    supportedMassAboveKg[sID, default: 0.0] += share
                }
            }
        }

        // 2. Update each block's stresses, strain, vectors, chain tension, and displacement
        for snap in snapshots {
            guard var state = states[snap.blockID] else { continue }

            let speed = simd_length(snap.linearVelocity)
            state.speedMS = speed

            // Decay transient dynamic impact stress & shear smoothly so students can observe the wave
            state.dynamicImpactStressMPa *= decayFactor
            state.shearStressMPa *= decayFactor
            state.lastImpactImpulseVectorNs *= impulseArrowDecay
            if state.dynamicImpactStressMPa < 0.005 { state.dynamicImpactStressMPa = 0 }
            if state.shearStressMPa < 0.005 { state.shearStressMPa = 0 }

            // Gravity force vector
            let weightN = state.massKg * PhysicsConstants.gravity
            state.gravityForceN = SIMD3<Double>(0, -weightN, 0)

            let overburdenKg = supportedMassAboveKg[snap.blockID] ?? 0.0
            let totalNormalForceN: Double

            if state.isChained {
                // Suspended block: calculate pendulum chain tension T = m * (g + v² / L)
                let pendulumL = chainPendulumLengths[snap.blockID] ?? 3.5
                let centripetalAccel = (speed * speed) / max(0.5, pendulumL)
                let totalTensionN = state.massKg * (PhysicsConstants.gravity + centripetalAccel)
                let chainCount = Double(max(1, chainCountsPerBlock[snap.blockID] ?? 1))
                let tensionPerChainN = totalTensionN / chainCount

                state.chainTensionKN = totalTensionN / 1000.0
                state.chainTensionVectorN = SIMD3<Double>(0, totalTensionN, 0)
                state.normalReactionForceN = .zero
                state.frictionForceN = .zero

                // Tensile stress in chain attachment lug / block anchor zone (effective lug area ~0.08 m²)
                state.staticCompressiveStressMPa = (tensionPerChainN / 0.08) / 1e6
                totalNormalForceN = 0
            } else {
                // Grounded or stacked masonry block
                let isSupported = snap.position.y <= (blockSizes[snap.blockID]?.y ?? 1.0) * 0.55 || overburdenKg > 0 || abs(snap.linearVelocity.y) < 0.2
                totalNormalForceN = isSupported ? (weightN + overburdenKg * PhysicsConstants.gravity) : 0.0

                // Static overburden stress σ = F_N / A_bearing (MPa)
                // Add a small self-weight mid-section compressive stress
                let normalStressPa = totalNormalForceN / state.bearingAreaM2
                state.staticCompressiveStressMPa = normalStressPa / 1e6
                state.normalReactionForceN = SIMD3<Double>(0, totalNormalForceN, 0)
                state.chainTensionKN = 0
                state.chainTensionVectorN = .zero

                // Kinetic friction force opposing horizontal motion: F_f = -μ * N * v̂_horiz
                let horizVel = SIMD3<Double>(snap.linearVelocity.x, 0, snap.linearVelocity.z)
                let horizSpeed = simd_length(horizVel)
                if horizSpeed > 0.08 && totalNormalForceN > 0 {
                    let frictionMagN = state.material.frictionCoefficient * totalNormalForceN
                    state.frictionForceN = -(horizVel / horizSpeed) * frictionMagN
                    // Sliding creates lateral shear stress at the base
                    let baseShearMPa = (frictionMagN / state.bearingAreaM2) / 1e6
                    state.shearStressMPa = max(state.shearStressMPa, baseShearMPa)
                } else {
                    state.frictionForceN = .zero
                }
            }

            // Track displacement from initial castle blueprint
            if !snap.isStatic {
                let displacement = simd_distance(snap.position, snap.initialPosition)
                if displacement > 0.65 {
                    state.isDisplaced = true
                }
            }

            recomputeDerivedMetrics(&state)
            states[snap.blockID] = state
        }
    }

    /// Computes von Mises equivalent stress σ_v = √(σ² + 3τ²) and Hooke's Law elastic strain ε = σ_v / E.
    private func recomputeDerivedMetrics(_ state: inout BlockStressState) {
        let totalNormalMPa = state.staticCompressiveStressMPa + state.dynamicImpactStressMPa
        let tauMPa = state.shearStressMPa

        // Von Mises yield criterion: σ_v = sqrt(σ² + 3 τ²)
        let vonMisesMPa = sqrt(totalNormalMPa * totalNormalMPa + 3.0 * tauMPa * tauMPa)
        state.vonMisesStressMPa = vonMisesMPa

        // Hooke's Law: ε = σ / E. Since σ is in MPa (1e6 Pa) and E is in GPa (1e9 Pa),
        // ε = (σ_MPa / E_GPa) * 1e-3, so microstrain με = ε * 1e6 = (σ_MPa / E_GPa) * 1000.
        state.microstrain = (vonMisesMPa / state.material.youngsModulusGPa) * 1000.0
    }

    /// Computes normalized colormap value [0, 1] for stress or strain heatmaps.
    /// Uses a perceptive power curve so both resting overburden gradients (0.05–0.4 MPa)
    /// and high-energy cannonball shockwaves (2–10+ MPa) read clearly.
    static func normalizedHeatmapValue(for state: BlockStressState, mode: VisualizationMode) -> Double {
        switch mode {
        case .realistic:
            return 0.0
        case .stressHeatmap:
            let ratio = max(0.0, state.stressRatio)
            // Square-root perceptual mapping so resting static loads (~0.04 ratio -> ~0.20 cyan)
            // stand out clearly against zero-load blocks (0.0 -> deep blue), while impact spikes hit 1.0 red!
            return min(1.0, pow(ratio, 0.52))
        case .strainHeatmap:
            let ratio = max(0.0, state.strainRatio)
            return min(1.0, pow(ratio, 0.55))
        }
    }

    /// Computes aggregate structure telemetry for the HUD.
    func summaryTelemetry(shotsFired: Int) -> StructureTelemetry {
        var total = 0
        var displaced = 0
        var fractured = 0
        var maxStress = 0.0
        var maxStrain = 0.0
        var maxTension = 0.0

        for state in states.values {
            total += 1
            if state.isDisplaced { displaced += 1 }
            if state.damageFraction >= 0.25 { fractured += 1 }
            if state.vonMisesStressMPa > maxStress { maxStress = state.vonMisesStressMPa }
            if state.microstrain > maxStrain { maxStrain = state.microstrain }
            if state.chainTensionKN > maxTension { maxTension = state.chainTensionKN }
        }

        return StructureTelemetry(
            totalBlocks: total,
            displacedBlocks: displaced,
            fracturedBlocks: fractured,
            maxStressMPa: maxStress,
            maxMicrostrain: maxStrain,
            maxChainTensionKN: maxTension,
            shotsFired: shotsFired
        )
    }
}
