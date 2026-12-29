import SwiftUI

/// Top tactical & educational HUD bar: castle selector, Stress/Strain heatmap switch,
/// Force Vectors, Ballistic Arc, Slow-Mo, Camera modes, and live Physics Telemetry strip.
struct EducationHUDView: View {
    @ObservedObject var controller: SiegeSceneController
    @Binding var showLevelPicker: Bool
    @Binding var showLabDrawer: Bool
    let isCompactWidth: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Row 1: Castle Title + Core Controls (fits cleanly in both portrait & landscape)
            HStack(spacing: 6) {
                Button {
                    showLevelPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "building.columns.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(controller.currentLevel.name)
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("\(controller.structureTelemetry.destructionPercent)% • \(controller.structureTelemetry.shotsFired) shots")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.78))
                                .lineLimit(1)
                        }
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.white.opacity(0.18), lineWidth: 1))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 2)

                // Camera Mode Menu
                Menu {
                    ForEach(CameraMode.allCases) { mode in
                        Button {
                            controller.setCameraMode(mode)
                        } label: {
                            Label(mode.title, systemImage: mode.systemImage)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: controller.cameraMode.systemImage)
                            .font(.caption.bold())
                        if !isCompactWidth {
                            Text(controller.cameraMode.title)
                                .font(.caption.bold())
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, isCompactWidth ? 9 : 10)
                    .frame(height: 32)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Slow-Motion / Pause controls
                if isCompactWidth {
                    HStack(spacing: 2) {
                        Button {
                            controller.togglePause()
                        } label: {
                            Image(systemName: controller.isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 11, weight: .bold))
                                .frame(width: 26, height: 28)
                        }
                        Button {
                            cycleSpeed()
                        } label: {
                            Text(speedLabel)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .frame(height: 24)
                                .background(Color.cyan.opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                                .foregroundStyle(.black)
                        }
                    }
                    .padding(2)
                    .foregroundStyle(.white)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    HStack(spacing: 3) {
                        Button {
                            controller.togglePause()
                        } label: {
                            Image(systemName: controller.isPaused ? "play.fill" : "pause.fill")
                                .font(.caption.bold())
                                .frame(width: 28, height: 28)
                        }
                        ForEach([0.25, 0.5, 1.0], id: \.self) { spd in
                            let active = !controller.isPaused && abs(controller.simulationSpeed - spd) < 0.05
                            Button {
                                controller.setSimulationSpeed(spd)
                            } label: {
                                Text(spd == 1.0 ? "1×" : (spd == 0.5 ? "½×" : "¼×"))
                                    .font(.caption2.monospacedDigit().bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 5)
                                    .background(active ? Color.cyan.opacity(0.85) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                                    .foregroundStyle(active ? .black : .white)
                            }
                        }
                    }
                    .padding(2)
                    .foregroundStyle(.white)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                // Physics Lab Drawer Toggle
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        showLabDrawer.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.caption.bold())
                        Text("Lab")
                            .font(.caption2.bold())
                    }
                    .foregroundStyle(showLabDrawer ? .black : .white)
                    .padding(.horizontal, 9)
                    .frame(height: 32)
                    .background(showLabDrawer ? Color.cyan : Color.black.opacity(0.48), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 1))
                }
                .buttonStyle(.plain)

                // Reset Level Button
                Button {
                    controller.resetCurrentLevel()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Reset Castle")
            }

            // Row 2: Quick Visualization Mode Pills (Horizontally scrollable, zero clipping)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(VisualizationMode.allCases) { mode in
                        let selected = controller.visualizationMode == mode
                        Button {
                            controller.setVisualizationMode(mode)
                        } label: {
                            Text(mode.shortLabel)
                                .font(.caption2.bold())
                                .foregroundStyle(selected ? .black : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    selected ? Color.yellow : Color.black.opacity(0.48),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    togglePill(
                        title: "Vectors",
                        icon: "arrow.up.and.down.and.arrow.left.and.right",
                        isOn: controller.showForceVectors,
                        activeColor: .green
                    ) {
                        controller.setShowForceVectors(!controller.showForceVectors)
                    }

                    togglePill(
                        title: "Arc",
                        icon: "point.topleft.down.to.point.bottomright.curvepath",
                        isOn: controller.showTrajectoryArc,
                        activeColor: .cyan
                    ) {
                        controller.setShowTrajectoryArc(!controller.showTrajectoryArc)
                    }

                    // Live Wind indicator pill
                    HStack(spacing: 4) {
                        Image(systemName: "wind")
                            .font(.caption2)
                        Text(String(format: "%+.1f m/s", controller.windVelocityMS.x))
                            .font(.caption2.monospacedDigit().bold())
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(.vertical, 1)
            }

            if controller.visualizationMode != .realistic {
                heatmapLegendBar
            }

            if showLabDrawer {
                physicsLabPanel
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private var speedLabel: String {
        if controller.isPaused { return "0×" }
        if controller.simulationSpeed < 0.35 { return "¼×" }
        if controller.simulationSpeed < 0.75 { return "½×" }
        return "1×"
    }

    private func cycleSpeed() {
        if controller.simulationSpeed > 0.75 {
            controller.setSimulationSpeed(0.5)
        } else if controller.simulationSpeed > 0.35 {
            controller.setSimulationSpeed(0.25)
        } else {
            controller.setSimulationSpeed(1.0)
        }
    }

    private func togglePill(title: String, icon: String, isOn: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption2.bold())
                .foregroundStyle(isOn ? .black : .white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isOn ? activeColor : Color.black.opacity(0.48), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var heatmapLegendBar: some View {
        HStack(spacing: 6) {
            Text(controller.visualizationMode == .stressHeatmap ? "0 MPa" : "0 με")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)

            LinearGradient(
                colors: [
                    Color(red: 0.13, green: 0.34, blue: 0.78),
                    Color(red: 0.08, green: 0.70, blue: 0.80),
                    Color(red: 0.25, green: 0.82, blue: 0.38),
                    Color(red: 0.98, green: 0.82, blue: 0.14),
                    Color(red: 0.96, green: 0.38, blue: 0.10),
                    Color(red: 0.88, green: 0.08, blue: 0.12)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 8)
            .clipShape(Capsule())
            .frame(maxWidth: 140)

            Text(controller.visualizationMode == .stressHeatmap ? "Yield" : "400+ με")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)

            Text("• Tap block")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
    }

    private var physicsLabPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: 6),
                count: isCompactWidth ? 3 : 5
            )
            LazyVGrid(columns: columns, spacing: 6) {
                metricTile(
                    title: "Peak Stress σᵥ",
                    value: String(format: "%.2f MPa", controller.structureTelemetry.maxStressMPa),
                    color: .orange
                )
                metricTile(
                    title: "Peak Strain ε",
                    value: String(format: "%.0f με", controller.structureTelemetry.maxMicrostrain),
                    color: .yellow
                )
                metricTile(
                    title: "Chain T",
                    value: String(format: "%.1f kN", controller.structureTelemetry.maxChainTensionKN),
                    color: .purple
                )
                metricTile(
                    title: "Shot KE",
                    value: String(format: "%.1f kJ", controller.projectileTelemetry.isInFlight ? controller.projectileTelemetry.kineticEnergyKJ : controller.projectileTelemetry.muzzleKineticEnergyKJ),
                    color: .cyan
                )
                metricTile(
                    title: "Air Drag F_d",
                    value: String(format: "%.0f N", controller.projectileTelemetry.dragForceN),
                    color: .red
                )
            }

            // Wind Experiment Slider + Vacuum Arc Comparison Toggle
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Crosswind:")
                        .font(.caption2.bold())
                        .foregroundStyle(.white.opacity(0.85))
                    Slider(
                        value: Binding(
                            get: { controller.windVelocityMS.x },
                            set: { controller.setWindX($0) }
                        ),
                        in: -12...12,
                        step: 0.5
                    )
                    .tint(.cyan)
                    Text(String(format: "%+.1f m/s", controller.windVelocityMS.x))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 56, alignment: .trailing)
                }

                Toggle(isOn: Binding(
                    get: { controller.showVacuumComparison },
                    set: { controller.setShowVacuumComparison($0) }
                )) {
                    Text("Compare Vacuum vs Drag Arc")
                        .font(.caption2.bold())
                        .foregroundStyle(.white)
                }
                .toggleStyle(.switch)
                .tint(.cyan)
            }

            if controller.showForceVectors {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        legendDot("Weight mg", color: Color(red: 0.25, green: 0.56, blue: 1.0))
                        legendDot("Normal N", color: Color(red: 0.18, green: 0.88, blue: 0.45))
                        legendDot("Friction f", color: .orange)
                        legendDot("Impulse J", color: .yellow)
                        legendDot("Chain T", color: .purple)
                        legendDot("Vel v", color: .cyan)
                        legendDot("Drag Fd", color: .red)
                    }
                }
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(.yellow)
                Text("\(controller.currentLevel.engineeringConcept): \(controller.currentLevel.engineeringTip)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.22), lineWidth: 1)
        )
    }

    private func metricTile(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
            Text(value)
                .font(.caption.monospacedDigit().bold())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8))
    }

    private func legendDot(_ label: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}
