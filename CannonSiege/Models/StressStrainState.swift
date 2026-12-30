import Foundation
import simd
import UIKit

/// Visualization mode for the educational overlay.
enum VisualizationMode: String, CaseIterable, Identifiable, Sendable {
    case realistic
    case stressHeatmap
    case strainHeatmap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .realistic: return "Realistic"
        case .stressHeatmap: return "Stress (σ)"
        case .strainHeatmap: return "Strain (ε)"
        }
    }

    var shortLabel: String {
        switch self {
        case .realistic: return "Normal"
        case .stressHeatmap: return "Stress σ"
        case .strainHeatmap: return "Strain ε"
        }
    }

    var legendUnit: String {
        switch self {
        case .realistic: return ""
        case .stressHeatmap: return "MPa (von Mises σ_v)"
        case .strainHeatmap: return "με (Elastic Strain ε = σ/E)"
        }
    }
}

/// Camera perspective modes.
enum CameraMode: String, CaseIterable, Identifiable, Sendable {
    case cannonForward
    case followShot
    case freeOrbit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cannonForward: return "Cannon View"
        case .followShot: return "Follow Shot"
        case .freeOrbit: return "Inspect Castle"
        }
    }

    var systemImage: String {
        switch self {
        case .cannonForward: return "scope"
        case .followShot: return "arrow.up.right.circle"
        case .freeOrbit: return "cube.transparent"
        }
    }
}

/// Real-time structural mechanics state for a single building block.
struct BlockStressState: Sendable {
    let blockID: String
    let label: String
    let material: BlockMaterial
    let dimensions: SIMD3<Double>   // width, height, depth (m)
    let massKg: Double
    let isChained: Bool

    /// True load-bearing horizontal cross-section area A = (width * depth) / scale² (m²)
    var bearingAreaM2: Double {
        max(0.05, (dimensions.x * dimensions.z) / PhysicsConstants.blockAreaScale)
    }

    /// Static + resting normal compressive stress σ_static (MPa)
    var staticCompressiveStressMPa: Double = 0.0

    /// Dynamic impact normal stress σ_impact (MPa) from recent collisions
    var dynamicImpactStressMPa: Double = 0.0

    /// Shear stress τ (MPa) from lateral friction / tangential impact
    var shearStressMPa: Double = 0.0

    /// Von Mises equivalent stress σ_v = sqrt(σ² + 3τ²) (MPa)
    var vonMisesStressMPa: Double = 0.0

    /// Elastic strain ε = σ_v / E expressed in microstrain (με = ε × 10⁶)
    var microstrain: Double = 0.0

    /// Peak impact impulse J recorded on this block (N·s)
    var peakImpulseNs: Double = 0.0

    /// Latest impact force F = J / Δt (kN)
    var latestImpactForceKN: Double = 0.0

    /// Current chain tension T (kN) if suspended by chains
    var chainTensionKN: Double = 0.0

    /// Current speed (m/s)
    var speedMS: Double = 0.0

    /// Accumulated structural fracture/damage (0.0 = intact, 1.0 = shattered)
    var damageFraction: Double = 0.0

    /// Number of significant projectile hits absorbed by this block
    var hitCount: Int = 0

    /// Whether the block has exceeded its fracture toughness and shattered into rubble
    var isShattered: Bool = false

    /// Remaining structural integrity percentage (100% -> 0%)
    var integrityPercent: Int {
        Int(round(max(0.0, 1.0 - damageFraction) * 100.0))
    }

    /// Visual cracking stage: 0 = intact, 1 = hairline cracks, 2 = deep structural fractures
    var crackStage: Int {
        if damageFraction >= 0.60 { return 2 }
        if damageFraction >= 0.24 { return 1 }
        return 0
    }

    /// Whether the block has been knocked away from its initial resting position
    var isDisplaced: Bool = false

    /// Normalized stress ratio against material failure threshold (0...1+)
    var stressRatio: Double {
        guard material.failureStressMPa > 0 else { return 0 }
        return vonMisesStressMPa / material.failureStressMPa
    }

    /// Normalized strain ratio for colormap (0...1 maps 0...450 με)
    var strainRatio: Double {
        min(1.2, microstrain / 400.0)
    }

    /// Structural safety factor SF = σ_fail / σ_v
    var safetyFactor: Double {
        guard vonMisesStressMPa > 0.001 else { return 99.9 }
        return min(99.9, material.failureStressMPa / vonMisesStressMPa)
    }

    /// Live force vectors in world coordinates (Newtons) for 3D educational arrows
    var gravityForceN: SIMD3<Double> = .zero
    var normalReactionForceN: SIMD3<Double> = .zero
    var frictionForceN: SIMD3<Double> = .zero
    var lastImpactImpulseVectorNs: SIMD3<Double> = .zero
    var chainTensionVectorN: SIMD3<Double> = .zero
}

/// Engineering heatmap color mapper (Blue -> Cyan -> Green -> Yellow -> Orange -> Red).
enum EngineeringColorMap {
    static func color(forNormalizedValue raw: Double) -> UIColor {
        let t = max(0.0, min(1.0, raw))
        // 5-stop scientific engineering ramp
        let stops: [(Double, Double, Double, Double)] = [
            (0.00, 0.13, 0.34, 0.78), // Deep cool blue (low load)
            (0.25, 0.08, 0.70, 0.80), // Cyan-teal
            (0.50, 0.25, 0.82, 0.38), // Emerald green
            (0.75, 0.98, 0.82, 0.14), // Amber-yellow
            (0.92, 0.96, 0.38, 0.10), // Hot orange
            (1.00, 0.88, 0.08, 0.12)  // Failure crimson
        ]

        for i in 0..<(stops.count - 1) {
            let a = stops[i]
            let b = stops[i + 1]
            if t >= a.0 && t <= b.0 {
                let localT = (t - a.0) / max(0.0001, b.0 - a.0)
                let r = a.1 + (b.1 - a.1) * localT
                let g = a.2 + (b.2 - a.2) * localT
                let bl = a.3 + (b.3 - a.3) * localT
                return UIColor(red: r, green: g, blue: bl, alpha: 1.0)
            }
        }
        return UIColor(red: 0.88, green: 0.08, blue: 0.12, alpha: 1.0)
    }
}
