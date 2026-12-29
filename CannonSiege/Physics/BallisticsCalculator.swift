import Foundation
import simd

/// Sample point along a predicted ballistic trajectory.
struct TrajectoryPoint: Sendable {
    let time: Double
    let position: SIMD3<Double>
    let velocity: SIMD3<Double>
    let speed: Double
    let dragForceN: Double
}

/// Complete ballistic prediction comparing real aerodynamic drag + wind against ideal vacuum motion.
struct BallisticPrediction: Sendable {
    let dragPoints: [TrajectoryPoint]
    let vacuumPoints: [TrajectoryPoint]
    let estimatedRangeMeters: Double
    let vacuumRangeMeters: Double
    let maxAltitudeMeters: Double
    let timeOfFlightSeconds: Double
}

/// Pure physics ballistics solver using 4th-order Runge-Kutta (RK4) integration
/// with gravity, quadratic air drag F_d = -1/2 * ρ * C_d * A * |v_rel| * v_rel, and 3D wind.
enum BallisticsCalculator {

    /// Computes unit launch direction vector in SceneKit world coordinates where:
    /// - Forward downrange is `-Z`
    /// - Up is `+Y`
    /// - Right is `+X`
    /// - `pitchDegrees`: elevation angle above horizontal (0°..45°)
    /// - `yawDegrees`: horizontal traverse (-35° left .. +35° right)
    static func launchDirection(pitchDegrees: Double, yawDegrees: Double) -> SIMD3<Double> {
        let pitchRad = pitchDegrees * .pi / 180.0
        let yawRad = yawDegrees * .pi / 180.0

        let cosPitch = cos(pitchRad)
        let x = sin(yawRad) * cosPitch
        let y = sin(pitchRad)
        let z = -cos(yawRad) * cosPitch
        return simd_normalize(SIMD3<Double>(x, y, z))
    }

    /// Computes aerodynamic drag force vector (in Newtons) acting on a spherical projectile.
    /// F_d = -0.5 * ρ_air * C_d * A * |v - v_wind| * (v - v_wind)
    static func aerodynamicDragForce(
        velocity: SIMD3<Double>,
        windVelocity: SIMD3<Double>,
        projectile: ProjectileType,
        airDensity: Double = PhysicsConstants.airDensity
    ) -> SIMD3<Double> {
        let relativeVelocity = velocity - windVelocity
        let relativeSpeed = simd_length(relativeVelocity)
        guard relativeSpeed > 1e-6 else { return .zero }

        let dragCoeffFactor = 0.5 * airDensity * projectile.dragCoefficient * projectile.crossSectionalAreaM2
        return -dragCoeffFactor * relativeSpeed * relativeVelocity
    }

    /// Computes net acceleration vector (gravity + aerodynamic drag / mass).
    static func acceleration(
        velocity: SIMD3<Double>,
        windVelocity: SIMD3<Double>,
        projectile: ProjectileType,
        includeDrag: Bool
    ) -> SIMD3<Double> {
        var acc = SIMD3<Double>(0, -PhysicsConstants.gravity, 0)
        if includeDrag {
            let dragForce = aerodynamicDragForce(
                velocity: velocity,
                windVelocity: windVelocity,
                projectile: projectile
            )
            acc += dragForce / projectile.massKg
        }
        return acc
    }

    /// Integrates both the real aerodynamic (drag + wind) and ideal vacuum trajectories using RK4.
    static func predictTrajectory(
        origin: SIMD3<Double>,
        pitchDegrees: Double,
        yawDegrees: Double,
        muzzleSpeedMS: Double,
        projectile: ProjectileType,
        windVelocity: SIMD3<Double>,
        stepDt: Double = 0.04,
        maxTime: Double = 6.0
    ) -> BallisticPrediction {
        let dir = launchDirection(pitchDegrees: pitchDegrees, yawDegrees: yawDegrees)
        let initialVel = dir * muzzleSpeedMS

        let dragPoints = integrateTrajectory(
            origin: origin,
            initialVelocity: initialVel,
            projectile: projectile,
            windVelocity: windVelocity,
            includeDrag: true,
            dt: stepDt,
            maxTime: maxTime
        )

        let vacuumPoints = integrateTrajectory(
            origin: origin,
            initialVelocity: initialVel,
            projectile: projectile,
            windVelocity: .zero,
            includeDrag: false,
            dt: stepDt,
            maxTime: maxTime
        )

        let dragLast = dragPoints.last?.position ?? origin
        let vacLast = vacuumPoints.last?.position ?? origin

        let dragRange = hypot(dragLast.x - origin.x, dragLast.z - origin.z)
        let vacRange = hypot(vacLast.x - origin.x, vacLast.z - origin.z)
        let maxAlt = dragPoints.map(\.position.y).max() ?? origin.y
        let tof = dragPoints.last?.time ?? 0.0

        return BallisticPrediction(
            dragPoints: dragPoints,
            vacuumPoints: vacuumPoints,
            estimatedRangeMeters: dragRange,
            vacuumRangeMeters: vacRange,
            maxAltitudeMeters: maxAlt,
            timeOfFlightSeconds: tof
        )
    }

    private static func integrateTrajectory(
        origin: SIMD3<Double>,
        initialVelocity: SIMD3<Double>,
        projectile: ProjectileType,
        windVelocity: SIMD3<Double>,
        includeDrag: Bool,
        dt: Double,
        maxTime: Double
    ) -> [TrajectoryPoint] {
        var pos = origin
        var vel = initialVelocity
        var t = 0.0
        var points: [TrajectoryPoint] = []
        points.reserveCapacity(Int(maxTime / dt) + 2)

        let initialDrag = includeDrag
            ? simd_length(aerodynamicDragForce(velocity: vel, windVelocity: windVelocity, projectile: projectile))
            : 0.0
        points.append(TrajectoryPoint(time: t, position: pos, velocity: vel, speed: simd_length(vel), dragForceN: initialDrag))

        while t < maxTime {
            // 4th-order Runge-Kutta (RK4)
            let k1v = acceleration(velocity: vel, windVelocity: windVelocity, projectile: projectile, includeDrag: includeDrag)
            let k1p = vel

            let v2 = vel + 0.5 * dt * k1v
            let k2v = acceleration(velocity: v2, windVelocity: windVelocity, projectile: projectile, includeDrag: includeDrag)
            let k2p = v2

            let v3 = vel + 0.5 * dt * k2v
            let k3v = acceleration(velocity: v3, windVelocity: windVelocity, projectile: projectile, includeDrag: includeDrag)
            let k3p = v3

            let v4 = vel + dt * k3v
            let k4v = acceleration(velocity: v4, windVelocity: windVelocity, projectile: projectile, includeDrag: includeDrag)
            let k4p = v4

            let nextPos = pos + (dt / 6.0) * (k1p + 2.0 * k2p + 2.0 * k3p + k4p)
            let nextVel = vel + (dt / 6.0) * (k1v + 2.0 * k2v + 2.0 * k3v + k4v)
            let nextT = t + dt

            // Interpolate exact ground intersection y = 0
            if nextPos.y <= 0.0 && pos.y > 0.0 {
                let frac = pos.y / max(1e-6, pos.y - nextPos.y)
                let groundPos = pos + frac * (nextPos - pos)
                let groundVel = vel + frac * (nextVel - vel)
                let groundT = t + frac * dt
                let dragMag = includeDrag
                    ? simd_length(aerodynamicDragForce(velocity: groundVel, windVelocity: windVelocity, projectile: projectile))
                    : 0.0
                points.append(TrajectoryPoint(
                    time: groundT,
                    position: SIMD3<Double>(groundPos.x, 0.0, groundPos.z),
                    velocity: groundVel,
                    speed: simd_length(groundVel),
                    dragForceN: dragMag
                ))
                break
            }

            pos = nextPos
            vel = nextVel
            t = nextT

            let dragMag = includeDrag
                ? simd_length(aerodynamicDragForce(velocity: vel, windVelocity: windVelocity, projectile: projectile))
                : 0.0
            points.append(TrajectoryPoint(time: t, position: pos, velocity: vel, speed: simd_length(vel), dragForceN: dragMag))
        }

        return points
    }
}
