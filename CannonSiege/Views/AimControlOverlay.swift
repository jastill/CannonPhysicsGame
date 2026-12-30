import Combine
import SwiftUI
import UIKit

/// Streamlined iPhone/iPad bottom HUD for native touch aiming and hold-to-charge artillery firing:
/// - Swipe directly on the 3D scene to aim up, down, left, and right.
/// - Press and hold the FIRE button to cycle power continuously up and down (22–78 m/s).
/// - Release FIRE at the desired power level on the live power gauge to launch.
struct AimControlOverlay: View {
    @ObservedObject var controller: SiegeSceneController
    let isCompactWidth: Bool

    @State private var isCharging: Bool = false
    @State private var chargeStartTime: Date = .now
    @State private var isRising: Bool = true
    @State private var lastBounceSign: Int = 1

    private let halfCycleSeconds: Double = 1.25
    private let chargeTimer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if isCompactWidth {
                compactPortraitLayout
            } else {
                wideLandscapeLayout
            }
        }
        .onReceive(chargeTimer) { now in
            guard isCharging else { return }
            let elapsed = now.timeIntervalSince(chargeStartTime)
            let period = 2.0 * halfCycleSeconds
            let phase = elapsed.truncatingRemainder(dividingBy: period)
            let rising = phase <= halfCycleSeconds
            let fraction = rising
                ? (phase / halfCycleSeconds)
                : (2.0 - phase / halfCycleSeconds)

            let bounceSign = rising ? 1 : -1
            if bounceSign != lastBounceSign {
                lastBounceSign = bounceSign
                let tick = UIImpactFeedbackGenerator(style: .light)
                tick.impactOccurred()
            }
            isRising = rising

            let speed = SiegeSceneController.minMuzzleSpeedMS
                + fraction * (SiegeSceneController.maxMuzzleSpeedMS - SiegeSceneController.minMuzzleSpeedMS)
            controller.setMuzzleSpeed(speed)
        }
    }

    // MARK: - Portrait / Compact iPhone Layout
    private var compactPortraitLayout: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ammoSelectorBar(compact: true)
                Spacer(minLength: 4)
                aimReadoutPill
            }

            HStack(alignment: .center, spacing: 10) {
                powerGaugeCard
                holdToFireButton(compact: true)
            }
        }
    }

    // MARK: - Landscape / Wide Layout
    private var wideLandscapeLayout: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                aimReadoutPill
                powerGaugeCard
                    .frame(width: 248)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 8) {
                ammoSelectorBar(compact: false)
                holdToFireButton(compact: false)
            }
        }
    }

    // MARK: - Subviews
    private var aimReadoutPill: some View {
        Button {
            controller.setAim(pitch: 10.0, yaw: 0.0)
        } label: {
            VStack(alignment: .trailing, spacing: 1) {
                HStack(spacing: 6) {
                    Image(systemName: "scope")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                    Text(String(format: "↗%.0f°", controller.pitchDegrees))
                        .foregroundStyle(.cyan)
                    Text(String(format: "↔%+.0f°", controller.yawDegrees))
                        .foregroundStyle(.yellow)
                }
                .font(.system(size: 11, weight: .bold, design: .monospaced))

                if let target = controller.aimedTargetLabel {
                    Text("🎯 \(target)")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                } else if let pred = controller.currentPrediction {
                    Text(String(format: "%.0fm (vac %.0fm)", pred.estimatedRangeMeters, pred.vacuumRangeMeters))
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.82))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Re-center Cannon Aim")
    }

    private var powerGaugeCard: some View {
        let fraction = controller.muzzlePowerFraction
        let percent = Int(round(fraction * 100.0))

        return VStack(spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: isCharging ? (isRising ? "arrow.up.circle.fill" : "arrow.down.circle.fill") : "bolt.fill")
                    .font(.caption.bold())
                    .foregroundStyle(powerTint(for: fraction))
                Text(isCharging ? (isRising ? "CHARGING ▲" : "CYCLING ▼") : "POWER")
                    .font(.system(size: 10, weight: .black))
                    .tracking(0.6)
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Text("\(percent)% • \(Int(round(controller.muzzleSpeedMS))) m/s")
                    .font(.caption2.monospacedDigit().bold())
                    .foregroundStyle(powerTint(for: fraction))
            }

            // Live oscillating power bar with bright cursor marker
            GeometryReader { geo in
                let barWidth = max(1, geo.size.width)
                let fillWidth = max(6, barWidth * CGFloat(fraction))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.black.opacity(0.45))

                    LinearGradient(
                        colors: [.green, .cyan, .yellow, .orange, .red],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: barWidth)
                    .mask(
                        HStack(spacing: 0) {
                            Capsule()
                                .frame(width: fillWidth)
                            Spacer(minLength: 0)
                        }
                    )

                    // Tick marks at 25%, 50%, 75%
                    HStack {
                        Spacer()
                        Rectangle().fill(.white.opacity(0.28)).frame(width: 1, height: 10)
                        Spacer()
                        Rectangle().fill(.white.opacity(0.28)).frame(width: 1, height: 10)
                        Spacer()
                        Rectangle().fill(.white.opacity(0.28)).frame(width: 1, height: 10)
                        Spacer()
                    }

                    // Glowing live position indicator needle
                    Capsule()
                        .fill(.white)
                        .frame(width: 4, height: 16)
                        .shadow(color: powerTint(for: fraction), radius: 5)
                        .offset(x: max(0, min(barWidth - 4, fillWidth - 2)))
                }
            }
            .frame(height: 16)

            Text(isCharging ? "Release FIRE to launch" : "Swipe to aim • Hold FIRE to charge")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(isCharging ? 0.95 : 0.72))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isCharging ? powerTint(for: fraction).opacity(0.75) : .white.opacity(0.18),
                    lineWidth: isCharging ? 1.6 : 1
                )
        )
    }

    private func powerTint(for fraction: Double) -> Color {
        if fraction < 0.35 { return .green }
        if fraction < 0.65 { return .yellow }
        if fraction < 0.85 { return .orange }
        return .red
    }

    private func ammoSelectorBar(compact: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(ProjectileType.allCases) { ammo in
                let selected = controller.selectedProjectile == ammo
                Button {
                    controller.setProjectileType(ammo)
                } label: {
                    VStack(spacing: 0) {
                        Text(ammo.shortName)
                            .font(.system(size: compact ? 10 : 11, weight: .bold))
                            .lineLimit(1)
                        Text("\(Int(ammo.massKg))kg")
                            .font(.system(size: 8, design: .monospaced))
                            .opacity(0.85)
                    }
                    .foregroundStyle(selected ? .black : .white)
                    .padding(.horizontal, compact ? 7 : 10)
                    .padding(.vertical, compact ? 5 : 6)
                    .background(
                        selected ? Color.orange : Color.black.opacity(0.45),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(.white.opacity(selected ? 0.8 : 0.2), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func holdToFireButton(compact: Bool) -> some View {
        let fraction = controller.muzzlePowerFraction
        return VStack(spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: isCharging ? "flame.circle.fill" : "flame.fill")
                    .font(.title3.bold())
                Text(isCharging ? "RELEASE" : "FIRE")
                    .font(.headline.weight(.black))
                    .tracking(1.0)
            }
            Text(isCharging ? "\(Int(round(controller.muzzleSpeedMS))) m/s" : "HOLD")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .opacity(0.92)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, compact ? 18 : 24)
        .padding(.vertical, compact ? 15 : 14)
        .background(
            LinearGradient(
                colors: isCharging
                    ? [Color(red: 1.0, green: 0.42 - fraction * 0.22, blue: 0.10), Color(red: 0.82, green: 0.10, blue: 0.06)]
                    : [Color(red: 0.90, green: 0.24, blue: 0.14), Color(red: 0.68, green: 0.11, blue: 0.08)],
                startPoint: .top,
                endPoint: .bottom
            ),
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    isCharging ? Color.yellow.opacity(0.9) : Color.white.opacity(0.38),
                    lineWidth: isCharging ? 2.2 : 1.5
                )
        )
        .shadow(
            color: (isCharging ? Color.orange : Color.red).opacity(isCharging ? 0.72 : 0.45),
            radius: isCharging ? 14 : 10,
            y: 4
        )
        .scaleEffect(isCharging ? 0.95 : 1.0)
        .animation(.easeOut(duration: 0.10), value: isCharging)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isCharging {
                        isCharging = true
                        isRising = true
                        lastBounceSign = 1
                        chargeStartTime = Date()
                        controller.setMuzzleSpeed(SiegeSceneController.minMuzzleSpeedMS)
                        let startHaptic = UIImpactFeedbackGenerator(style: .soft)
                        startHaptic.impactOccurred()
                    }
                }
                .onEnded { _ in
                    if isCharging {
                        isCharging = false
                        // Ensure a quick tap still delivers a usable medium-low launch velocity
                        if controller.muzzleSpeedMS < SiegeSceneController.minMuzzleSpeedMS + 4.0 {
                            controller.setMuzzleSpeed(34.0)
                        }
                        controller.fireCannon()
                    }
                }
        )
        .accessibilityLabel("Hold to charge cannon power and release to fire")
    }
}
