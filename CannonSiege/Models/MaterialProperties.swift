import Foundation
import UIKit

/// Real-world physical and mechanical material properties used for both
/// SceneKit rigid-body dynamics and educational stress/strain calculations.
enum BlockMaterial: String, CaseIterable, Identifiable, Codable, Sendable {
    case limestone
    case granite
    case brick
    case oakTimber
    case castIron
    case reinforcedStone

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .limestone: return "Carved Limestone"
        case .granite: return "Fortress Granite"
        case .brick: return "Kiln Masonry Brick"
        case .oakTimber: return "Seasoned Oak Timber"
        case .castIron: return "Cast Iron"
        case .reinforcedStone: return "Iron-Bound Ashlar"
        }
    }

    var shortName: String {
        switch self {
        case .limestone: return "Limestone"
        case .granite: return "Granite"
        case .brick: return "Brick"
        case .oakTimber: return "Oak Timber"
        case .castIron: return "Cast Iron"
        case .reinforcedStone: return "Bound Stone"
        }
    }

    /// Mass density ρ in kg/m³
    var densityKgPerM3: Double {
        switch self {
        case .limestone: return 2300.0
        case .granite: return 2700.0
        case .brick: return 1900.0
        case .oakTimber: return 750.0
        case .castIron: return 7200.0
        case .reinforcedStone: return 2950.0
        }
    }

    /// Young's modulus E in GPa (stiffness: σ = E * ε)
    var youngsModulusGPa: Double {
        switch self {
        case .limestone: return 28.0
        case .granite: return 52.0
        case .brick: return 16.0
        case .oakTimber: return 11.5
        case .castIron: return 110.0
        case .reinforcedStone: return 42.0
        }
    }

    /// Young's modulus in Pa
    var youngsModulusPa: Double { youngsModulusGPa * 1e9 }

    /// Effective structural yield / fracture threshold in MPa (scaled for mortar/jointed masonry realism)
    /// Real intact stone has higher lab compressive strength, while mortared masonry joints fail at lower stress.
    var failureStressMPa: Double {
        switch self {
        case .limestone: return 4.5
        case .granite: return 9.0
        case .brick: return 3.2
        case .oakTimber: return 5.5
        case .castIron: return 18.0
        case .reinforcedStone: return 11.5
        }
    }

    /// Static/kinetic Coulomb friction coefficient μ
    var frictionCoefficient: Double {
        switch self {
        case .limestone: return 0.58
        case .granite: return 0.54
        case .brick: return 0.62
        case .oakTimber: return 0.48
        case .castIron: return 0.38
        case .reinforcedStone: return 0.56
        }
    }

    /// Coefficient of restitution e (0 = perfectly inelastic, 1 = perfectly elastic)
    var restitution: Double {
        switch self {
        case .limestone: return 0.08
        case .granite: return 0.12
        case .brick: return 0.07
        case .oakTimber: return 0.22
        case .castIron: return 0.30
        case .reinforcedStone: return 0.14
        }
    }

    /// Typical impact contact duration Δt (seconds) used to convert impulse J into peak force F = J / Δt
    var contactDurationSeconds: Double {
        switch self {
        case .limestone: return 0.012
        case .granite: return 0.008
        case .brick: return 0.015
        case .oakTimber: return 0.022
        case .castIron: return 0.006
        case .reinforcedStone: return 0.010
        }
    }

    /// Material brittleness index (0.0 = highly ductile, 1.0 = glass-brittle).
    /// Controls how rapidly repeated stress cycles propagate cracks until catastrophic shattering.
    var brittleness: Double {
        switch self {
        case .brick: return 0.88
        case .limestone: return 0.72
        case .granite: return 0.52
        case .castIron: return 0.42
        case .reinforcedStone: return 0.38
        case .oakTimber: return 0.28
        }
    }

    var brittlenessLabel: String {
        switch brittleness {
        case 0.80...: return "Very Brittle"
        case 0.65..<0.80: return "Brittle"
        case 0.45..<0.65: return "Semi-Brittle"
        case 0.35..<0.45: return "Tough"
        default: return "Ductile"
        }
    }

    /// How this material physically fails once cumulative fracture damage reaches 100%.
    enum FailureMode: String, Codable, Sendable {
        /// Brittle ceramics/masonry fracture along multi-directional cracks into rubble chunks.
        case shatter
        /// Fibrous timber bends, splits along the grain, snaps into 2 broken halves, and sheds splinters.
        case snapAndSplinter
        /// Dense forged/cast metal resists shattering and splits cleanly into heavy chunks only under extreme load.
        case dentAndFracture
    }

    var failureMode: FailureMode {
        switch self {
        case .oakTimber:
            return .snapAndSplinter
        case .castIron:
            return .dentAndFracture
        case .brick, .limestone, .granite, .reinforcedStone:
            return .shatter
        }
    }

    /// Subdivision grid (nx, ny, nz) used when brittle masonry shatters into debris chunks.
    var shatterGrid: (Int, Int, Int) {
        switch self {
        case .oakTimber: return (2, 1, 1)
        case .castIron: return (2, 1, 1)
        default: return (2, 2, 2)
        }
    }

    /// Color of chips/dust/splinters ejected on direct cannonball impact.
    var impactParticleColor: UIColor {
        switch self {
        case .brick: return UIColor(red: 0.72, green: 0.34, blue: 0.24, alpha: 0.72)
        case .oakTimber: return UIColor(red: 0.68, green: 0.46, blue: 0.24, alpha: 0.85)
        case .castIron: return UIColor(red: 1.0, green: 0.78, blue: 0.32, alpha: 0.92)
        case .granite, .reinforcedStone: return UIColor(red: 0.64, green: 0.66, blue: 0.68, alpha: 0.68)
        case .limestone: return UIColor(red: 0.82, green: 0.78, blue: 0.70, alpha: 0.68)
        }
    }

    var engineeringNote: String {
        switch self {
        case .limestone:
            return "High compressive strength, brittle in tension. Classic medieval castle masonry."
        case .granite:
            return "Very dense and stiff (E = 52 GPa). Resists deformation with low strain under heavy loads."
        case .brick:
            return "Lighter masonry with high friction (μ = 0.75) but lower fracture resistance."
        case .oakTimber:
            return "Flexible (E = 11.5 GPa) so it absorbs impact with visibly higher elastic strain before failing."
        case .castIron:
            return "Extremely dense and stiff. Transfers shock waves rapidly with minimal strain."
        case .reinforcedStone:
            return "Ashlar stone banded with iron straps for high combined compressive and shear strength."
        }
    }

    var baseColor: UIColor {
        switch self {
        case .limestone: return UIColor(red: 0.76, green: 0.73, blue: 0.66, alpha: 1.0)
        case .granite: return UIColor(red: 0.50, green: 0.53, blue: 0.56, alpha: 1.0)
        case .brick: return UIColor(red: 0.66, green: 0.34, blue: 0.26, alpha: 1.0)
        case .oakTimber: return UIColor(red: 0.52, green: 0.36, blue: 0.22, alpha: 1.0)
        case .castIron: return UIColor(red: 0.26, green: 0.28, blue: 0.31, alpha: 1.0)
        case .reinforcedStone: return UIColor(red: 0.58, green: 0.57, blue: 0.53, alpha: 1.0)
        }
    }
}

/// Cannonball ammunition types with real physical differences in mass, diameter, drag, and elasticity.
enum ProjectileType: String, CaseIterable, Identifiable, Codable, Sendable {
    case castIron
    case heavyGranite
    case denseSteel
    case hollowPractice

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .castIron: return "Cast Iron Shot"
        case .heavyGranite: return "Heavy Granite"
        case .denseSteel: return "Dense Steel"
        case .hollowPractice: return "Light Hollow"
        }
    }

    var shortName: String {
        switch self {
        case .castIron: return "Iron"
        case .heavyGranite: return "Granite"
        case .denseSteel: return "Steel"
        case .hollowPractice: return "Hollow"
        }
    }

    /// Physical mass in kilograms (heavy medieval bombard / siege mortar round shot)
    var massKg: Double {
        switch self {
        case .castIron: return 110.0
        case .heavyGranite: return 165.0
        case .denseSteel: return 135.0
        case .hollowPractice: return 32.0
        }
    }

    /// Physical radius in meters
    var radiusMeters: Double {
        switch self {
        case .castIron: return 0.32
        case .heavyGranite: return 0.40
        case .denseSteel: return 0.33
        case .hollowPractice: return 0.32
        }
    }

    /// Cross-sectional area A = π r² in m²
    var crossSectionalAreaM2: Double {
        Double.pi * radiusMeters * radiusMeters
    }

    /// Aerodynamic drag coefficient Cd for a sphere
    var dragCoefficient: Double {
        switch self {
        case .castIron: return 0.47
        case .heavyGranite: return 0.54
        case .denseSteel: return 0.44
        case .hollowPractice: return 0.50
        }
    }

    /// Bounce / elasticity
    var restitution: Double {
        switch self {
        case .castIron: return 0.24
        case .heavyGranite: return 0.14
        case .denseSteel: return 0.34
        case .hollowPractice: return 0.42
        }
    }

    var description: String {
        switch self {
        case .castIron: return "110 kg siege bombard ball. Blasts masonry & swings chains."
        case .heavyGranite: return "165 kg heavy mortar boulder. Massive knockdown impulse."
        case .denseSteel: return "135 kg dense penetrator. Low drag, peak kinetic energy."
        case .hollowPractice: return "32 kg light shell. Strongly curved by air drag & wind."
        }
    }

    var color: UIColor {
        switch self {
        case .castIron: return UIColor(red: 0.22, green: 0.24, blue: 0.27, alpha: 1.0)
        case .heavyGranite: return UIColor(red: 0.55, green: 0.52, blue: 0.48, alpha: 1.0)
        case .denseSteel: return UIColor(red: 0.38, green: 0.44, blue: 0.52, alpha: 1.0)
        case .hollowPractice: return UIColor(red: 0.78, green: 0.48, blue: 0.20, alpha: 1.0)
        }
    }
}

/// Global physics constants and consistent SceneKit simulation scaling.
/// Scaling all masses uniformly by `simMassScale` preserves exact velocities,
/// friction ratios, gravity acceleration, and momentum conservation while keeping
/// Bullet's rigid-body & joint solver maximally stable.
enum PhysicsConstants {
    static let gravity: Double = 9.81            // m/s²
    static let airDensity: Double = 1.225        // kg/m³ at sea level
    static let simMassScale: Double = 0.01       // 100 kg -> 1.0 Bullet mass unit
    static let fixedTimeStep: Double = 1.0 / 120.0
    /// Architectural display magnification so individual ashlar blocks are readable on a phone screen.
    /// Real block volume scales by 1 / scale³ and bearing area by 1 / scale² so masses match authentic
    /// 200–550 kg medieval masonry stones rather than multi-ton monoliths.
    static let blockArchitecturalScale: Double = 2.8
    static let blockVolumeScale: Double = blockArchitecturalScale * blockArchitecturalScale * blockArchitecturalScale
    static let blockAreaScale: Double = blockArchitecturalScale * blockArchitecturalScale
}
