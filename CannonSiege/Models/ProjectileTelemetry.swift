import Foundation
import simd

/// Live telemetry for the most recent (or currently airborne) cannonball shot.
struct ProjectileTelemetry: Sendable {
    var projectileType: ProjectileType = .castIron
    var launchSpeedMS: Double = 42.0
    var pitchDegrees: Double = 14.0
    var yawDegrees: Double = 0.0
    var currentSpeedMS: Double = 0.0
    var altitudeMeters: Double = 0.0
    var distanceTraveledMeters: Double = 0.0
    var kineticEnergyKJ: Double = 0.0
    var momentumKgMS: Double = 0.0
    var dragForceN: Double = 0.0
    var flightTimeSeconds: Double = 0.0
    var peakImpactImpulseNs: Double = 0.0
    var peakImpactForceKN: Double = 0.0
    var isInFlight: Bool = false

    /// Initial kinetic energy at muzzle: KE = 1/2 m v² (in kJ)
    var muzzleKineticEnergyKJ: Double {
        0.5 * projectileType.massKg * launchSpeedMS * launchSpeedMS / 1000.0
    }

    /// Initial momentum at muzzle: p = m v (in kg·m/s)
    var muzzleMomentumKgMS: Double {
        projectileType.massKg * launchSpeedMS
    }
}

/// Summary metrics for the whole structure shown in the top educational HUD.
struct StructureTelemetry: Sendable {
    var totalBlocks: Int = 0
    var displacedBlocks: Int = 0
    var fracturedBlocks: Int = 0
    var maxStressMPa: Double = 0.0
    var maxMicrostrain: Double = 0.0
    var maxChainTensionKN: Double = 0.0
    var shotsFired: Int = 0

    var destructionPercent: Int {
        guard totalBlocks > 0 else { return 0 }
        return Int(round((Double(displacedBlocks) / Double(totalBlocks)) * 100.0))
    }
}
