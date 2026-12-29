import SwiftUI

/// Streamlined iPhone/iPad bottom HUD for native touch aiming:
/// drag directly on the 3D screen to point the cannon up, down, left, and right;
/// tap the aim angle pill to re-center; adjust power, choose ammo, and fire.
struct AimControlOverlay: View {
    @ObservedObject var controller: SiegeSceneController
    let isCompactWidth: Bool

    var body: some View {
        if isCompactWidth {
            compactPortraitLayout
        } else {
            wideLandscapeLayout
        }
    }

    // MARK: - Portrait / Compact iPhone Layout
    private var compactPortraitLayout: some View {
        VStack(spacing: 8) {
            // Top mini-row: Ammo selector + tappable Pitch/Yaw/Range pill
            HStack(spacing: 6) {
                ammoSelectorBar(compact: true)
                Spacer(minLength: 4)
                aimReadoutPill
            }

            // Bottom row: Power slider (left) + FIRE button (right) — no directional buttons
            HStack(alignment: .center, spacing: 10) {
                powerControlCard
                fireButton(compact: true)
            }
        }
    }

    // MARK: - Landscape / Wide Layout
    private var wideLandscapeLayout: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                aimReadoutPill
                powerControlCard
                    .frame(width: 240)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 8) {
                ammoSelectorBar(compact: false)
                fireButton(compact: false)
            }
        }
    }

    // MARK: - Reusable Subviews
    private var aimReadoutPill: some View {
        Button {
            controller.setAim(pitch: 14.0, yaw: 0.0)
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

                if let pred = controller.currentPrediction {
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

    private var powerControlCard: some View {
        VStack(spacing: 3) {
            HStack {
                Label("Power", systemImage: "bolt.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("\(Int(controller.muzzleSpeedMS)) m/s")
                    .font(.caption.monospacedDigit().bold())
                    .foregroundStyle(.orange)
            }
            Slider(
                value: Binding(
                    get: { controller.muzzleSpeedMS },
                    set: { controller.setMuzzleSpeed($0) }
                ),
                in: 22...75,
                step: 1
            )
            .tint(.orange)
            Text("Swipe screen to aim cannon")
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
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

    private func fireButton(compact: Bool) -> some View {
        Button {
            controller.fireCannon()
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(compact ? .title3.bold() : .title3.bold())
                    Text("FIRE")
                        .font(.headline.weight(.black))
                        .tracking(1.1)
                }
                Text("\(Int(controller.selectedProjectile.massKg)) kg")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .opacity(0.9)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 20 : 24)
            .padding(.vertical, compact ? 14 : 13)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.90, green: 0.24, blue: 0.14), Color(red: 0.68, green: 0.11, blue: 0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.38), lineWidth: 1.5)
            )
            .shadow(color: .red.opacity(0.45), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }
}
