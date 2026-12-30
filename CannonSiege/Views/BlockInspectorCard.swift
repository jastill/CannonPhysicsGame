import SwiftUI

/// Live educational inspection card displayed when tapping any block or hanging chain in the castle.
/// Shows material constants, live stress/strain equations, friction, impact impulse, and chain tension.
struct BlockInspectorCard: View {
    let state: BlockStressState
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.label)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text("\(state.material.displayName)\(state.isChained ? " • Chain-Suspended" : "")")
                        .font(.caption2)
                        .foregroundStyle(.cyan)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

            Divider().background(.white.opacity(0.25))

            // Material & Physical Constants
            HStack(spacing: 10) {
                statCol("Mass m", String(format: "%.0f kg", state.massKg))
                statCol("Friction μ", String(format: "%.2f", state.material.frictionCoefficient))
                statCol("Modulus E", String(format: "%.1f GPa", state.material.youngsModulusGPa))
                statCol("Brittleness", String(format: "%.0f%%", state.material.brittleness * 100.0))
            }

            // Live Mechanics & Fracture Integrity Readouts
            VStack(spacing: 5) {
                progressRow(
                    label: "Integrity (\(state.material.brittlenessLabel) • \(state.hitCount) hits)",
                    valueText: state.isShattered ? "SHATTERED" : "\(state.integrityPercent)%",
                    fraction: max(0.0, 1.0 - state.damageFraction),
                    tint: state.damageFraction > 0.6 ? .red : (state.damageFraction > 0.25 ? .orange : .green)
                )
                progressRow(
                    label: "Von Mises Stress σᵥ = √(σ² + 3τ²)",
                    valueText: String(format: "%.2f MPa", state.vonMisesStressMPa),
                    fraction: min(1.0, state.stressRatio),
                    tint: state.stressRatio > 0.8 ? .red : (state.stressRatio > 0.4 ? .orange : .cyan)
                )
                progressRow(
                    label: "Elastic Strain ε = σᵥ / E",
                    valueText: String(format: "%.1f με", state.microstrain),
                    fraction: min(1.0, state.strainRatio),
                    tint: .yellow
                )
            }

            HStack(spacing: 12) {
                statCol("Normal σ", String(format: "%.2f MPa", state.staticCompressiveStressMPa + state.dynamicImpactStressMPa))
                statCol("Shear τ", String(format: "%.2f MPa", state.shearStressMPa))
                statCol("Safety SF", state.safetyFactor >= 99 ? "99+" : String(format: "%.1f×", state.safetyFactor))
                statCol("Peak Imp. J", String(format: "%.0f N·s", state.peakImpulseNs))
            }

            if state.isChained {
                HStack(spacing: 6) {
                    Image(systemName: "link")
                        .foregroundStyle(.purple)
                    Text(String(format: "Chain Tension T = m(g + v²/L): %.1f kN", state.chainTensionKN))
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundStyle(.purple)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.purple.opacity(0.18), in: RoundedRectangle(cornerRadius: 7))
            }

            Text(state.material.engineeringNote)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: 288)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.cyan.opacity(0.45), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
    }

    private func statCol(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.68))
            Text(value)
                .font(.caption2.monospacedDigit().bold())
                .foregroundStyle(.white)
        }
    }

    private func progressRow(label: String, valueText: String, fraction: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(valueText)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(tint)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.14))
                    Capsule()
                        .fill(tint)
                        .frame(width: max(4, geo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 6)
        }
    }
}
