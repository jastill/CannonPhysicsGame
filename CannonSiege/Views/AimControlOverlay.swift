import SwiftUI

/// Bottom HUD providing directional cannon aiming (Up/Down/Left/Right), muzzle speed control,
/// ammunition selection, and the Fire Artillery trigger. Adapts cleanly between Portrait and Landscape.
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

    // MARK: - Portrait / Narrow iPhone Layout (Zero Overflow)
    private var compactPortraitLayout: some View {
        VStack(spacing: 8) {
            // Compact Ammo Selector + Angle & Range Bar
            HStack(spacing: 6) {
                ammoSelectorBar(compact: true)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(spacing: 6) {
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
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Bottom Control Row: D-Pad (Left) | Muzzle Speed (Center) | FIRE (Right)
            HStack(alignment: .bottom, spacing: 8) {
                directionalPad(buttonSize: 32)
                    .padding(7)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(.white.opacity(0.18), lineWidth: 1)
                    )

                // Compact Muzzle Speed control
                VStack(spacing: 3) {
                    HStack {
                        Text("Power")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        Text("\(Int(controller.muzzleSpeedMS)) m/s")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.orange)
                    }
                    Slider(
                        value: Binding(
                            get: { controller.muzzleSpeedMS },
                            set: { controller.setMuzzleSpeed($0) }
                        ),
                        in: 20...68,
                        step: 1
                    )
                    .tint(.orange)
                    Text("Drag screen to aim")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(0.16), lineWidth: 1)
                )

                fireButton(compact: true)
            }
        }
    }

    // MARK: - Landscape / iPad Layout
    private var wideLandscapeLayout: some View {
        HStack(alignment: .bottom, spacing: 12) {
            HStack(spacing: 12) {
                directionalPad(buttonSize: 34)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Label(String(format: "%.1f°", controller.pitchDegrees), systemImage: "arrow.up.right")
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.cyan)
                        Label(String(format: "%+.1f°", controller.yawDegrees), systemImage: "arrow.left.and.right")
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(.yellow)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Muzzle Speed")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Text("\(Int(controller.muzzleSpeedMS)) m/s")
                                .font(.caption2.monospacedDigit().bold())
                                .foregroundStyle(.white)
                        }
                        Slider(
                            value: Binding(
                                get: { controller.muzzleSpeedMS },
                                set: { controller.setMuzzleSpeed($0) }
                            ),
                            in: 20...68,
                            step: 1
                        )
                        .tint(.orange)
                        .frame(width: 140)
                    }

                    if let pred = controller.currentPrediction {
                        Text(String(format: "Range: %.1fm (vac %.1fm)", pred.estimatedRangeMeters, pred.vacuumRangeMeters))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                }
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            )

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 8) {
                ammoSelectorBar(compact: false)
                fireButton(compact: false)
            }
        }
    }

    // MARK: - Reusable Subviews
    private func directionalPad(buttonSize: CGFloat) -> some View {
        VStack(spacing: 3) {
            aimButton(systemName: "chevron.up", label: "Aim Up", size: buttonSize) {
                controller.adjustAim(deltaPitch: 1.5, deltaYaw: 0)
            }
            HStack(spacing: 3) {
                aimButton(systemName: "chevron.left", label: "Aim Left", size: buttonSize) {
                    controller.adjustAim(deltaPitch: 0, deltaYaw: -2.0)
                }
                Button {
                    controller.setAim(pitch: 14.0, yaw: 0.0)
                } label: {
                    Image(systemName: "scope")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: buttonSize, height: buttonSize)
                        .background(.white.opacity(0.14), in: Circle())
                        .foregroundStyle(.white)
                }
                .accessibilityLabel("Center Aim")

                aimButton(systemName: "chevron.right", label: "Aim Right", size: buttonSize) {
                    controller.adjustAim(deltaPitch: 0, deltaYaw: 2.0)
                }
            }
            aimButton(systemName: "chevron.down", label: "Aim Down", size: buttonSize) {
                controller.adjustAim(deltaPitch: -1.5, deltaYaw: 0)
            }
        }
    }

    private func aimButton(systemName: String, label: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold))
                .frame(width: size, height: size)
                .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .foregroundStyle(.white)
        }
        .accessibilityLabel(label)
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
                HStack(spacing: 5) {
                    Image(systemName: "flame.fill")
                        .font(compact ? .subheadline.bold() : .title3.bold())
                    Text("FIRE")
                        .font(compact ? .subheadline.weight(.black) : .headline.weight(.black))
                        .tracking(1.0)
                }
                if !compact {
                    Text("\(Int(controller.selectedProjectile.massKg)) kg • \(Int(controller.muzzleSpeedMS)) m/s")
                        .font(.caption2.monospacedDigit())
                        .opacity(0.9)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 16 : 22)
            .padding(.vertical, compact ? 16 : 13)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.90, green: 0.24, blue: 0.14), Color(red: 0.68, green: 0.11, blue: 0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(.white.opacity(0.38), lineWidth: 1.5)
            )
            .shadow(color: .red.opacity(0.45), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }
}
