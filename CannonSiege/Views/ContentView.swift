import SwiftUI

/// Root view uniting the full-screen 3D SceneKit battlefield, forward-looking aiming reticle,
/// educational stress/strain HUD, block inspector card, and artillery controls.
struct ContentView: View {
    @StateObject private var controller = SiegeSceneController()
    @State private var showLevelPicker = false
    @State private var showLabDrawer = false

    var body: some View {
        GeometryReader { geo in
            let isCompactWidth = geo.size.width < 600

            ZStack {
                // Full-screen interactive 3D SceneKit world
                SceneViewContainer(controller: controller)
                    .ignoresSafeArea()

                // Subtle forward-looking gunner crosshair when in Cannon View
                if controller.cameraMode == .cannonForward {
                    gunnerReticle
                        .allowsHitTesting(false)
                }

                // Responsive HUD Overlay strictly bounded to viewport width
                VStack(spacing: 0) {
                    EducationHUDView(
                        controller: controller,
                        showLevelPicker: $showLevelPicker,
                        showLabDrawer: $showLabDrawer,
                        isCompactWidth: isCompactWidth
                    )
                    .padding(.horizontal, 10)
                    .padding(.top, 6)

                    Spacer()

                    // Floating Block Inspector Card when any block or chain is tapped
                    if let selected = controller.selectedBlockState {
                        HStack {
                            if !isCompactWidth { Spacer() }
                            BlockInspectorCard(state: selected) {
                                controller.selectBlock(withID: nil)
                            }
                            if isCompactWidth { Spacer() }
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 8)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }

                    // Bottom Artillery Aim & Fire Controls
                    AimControlOverlay(controller: controller, isCompactWidth: isCompactWidth)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 8)
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            controller.initializeIfNeeded()
            #if DEBUG
            applyDebugScreenshotSceneIfRequested()
            #endif
        }
        .sheet(isPresented: $showLevelPicker) {
            LevelPickerSheet(controller: controller)
        }
    }

    #if DEBUG
    private func applyDebugScreenshotSceneIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "--screenshot-scene"), idx + 1 < args.count else { return }
        let sceneID = args[idx + 1]
        switch sceneID {
        case "1":
            controller.loadLevel(LevelDefinition.allLevels[0])
            controller.setAim(pitch: 10.0, yaw: 0.0)
            controller.setMuzzleSpeed(46.0)
        case "2":
            controller.loadLevel(LevelDefinition.allLevels[1])
            controller.setVisualizationMode(.stressHeatmap)
            controller.setShowForceVectors(true)
            controller.setAim(pitch: 11.0, yaw: -4.0)
            controller.setMuzzleSpeed(48.0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                controller.selectBlock(withID: "HangingGate")
            }
        case "3":
            controller.loadLevel(LevelDefinition.allLevels[3])
            controller.setVisualizationMode(.strainHeatmap)
            controller.setShowForceVectors(false)
            controller.setProjectileType(.hollowPractice)
            controller.setAim(pitch: 15.0, yaw: -3.0)
            controller.setMuzzleSpeed(50.0)
            showLabDrawer = true
        case "4":
            controller.loadLevel(LevelDefinition.allLevels[2])
            controller.setProjectileType(.heavyGranite)
            controller.setAim(pitch: 9.0, yaw: 0.0)
            controller.setMuzzleSpeed(54.0)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                controller.fireCannon()
            }
        case "5":
            controller.loadLevel(LevelDefinition.allLevels[4])
            controller.setVisualizationMode(.stressHeatmap)
            controller.setShowForceVectors(true)
            controller.setCameraMode(.freeOrbit)
            controller.orbitCamera(deltaYaw: 0.35, deltaPitch: 0.06)
        default:
            break
        }
    }
    #endif

    private var gunnerReticle: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.35), lineWidth: 1.2)
                .frame(width: 28, height: 28)
            Circle()
                .fill(.cyan.opacity(0.8))
                .frame(width: 4, height: 4)
            Rectangle()
                .fill(.white.opacity(0.45))
                .frame(width: 10, height: 1)
                .offset(x: -18)
            Rectangle()
                .fill(.white.opacity(0.45))
                .frame(width: 10, height: 1)
                .offset(x: 18)
            Rectangle()
                .fill(.white.opacity(0.45))
                .frame(width: 1, height: 10)
                .offset(y: -18)
            Rectangle()
                .fill(.white.opacity(0.45))
                .frame(width: 1, height: 10)
                .offset(y: 18)
        }
    }
}

#Preview {
    ContentView()
}
