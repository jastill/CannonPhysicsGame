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
        }
        .sheet(isPresented: $showLevelPicker) {
            LevelPickerSheet(controller: controller)
        }
    }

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
