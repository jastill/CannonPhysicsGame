import SwiftUI
import SceneKit

/// Wraps SCNView with smooth touch-drag aiming (pitch/yaw), free-orbit inspection,
/// pinch zoom, and tap-to-inspect hit-testing for individual castle blocks & chains.
struct SceneViewContainer: UIViewRepresentable {
    @ObservedObject var controller: SiegeSceneController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = controller.scene
        scnView.pointOfView = controller.cameraNode
        scnView.delegate = controller
        scnView.isPlaying = true
        scnView.rendersContinuously = true
        scnView.antialiasingMode = .multisampling4X
        scnView.allowsCameraControl = false
        scnView.autoenablesDefaultLighting = false
        scnView.backgroundColor = .black

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        scnView.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)

        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePinch(_:)))
        scnView.addGestureRecognizer(pinch)

        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.pointOfView = controller.cameraNode
    }

    final class Coordinator: NSObject {
        let controller: SiegeSceneController
        private var lastPanPoint: CGPoint = .zero

        init(controller: SiegeSceneController) {
            self.controller = controller
        }

        @MainActor
        @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let location = gesture.location(in: view)

            switch gesture.state {
            case .began:
                lastPanPoint = location
            case .changed:
                let dx = Double(location.x - lastPanPoint.x)
                let dy = Double(location.y - lastPanPoint.y)
                lastPanPoint = location

                if controller.cameraMode == .freeOrbit {
                    controller.orbitCamera(
                        deltaYaw: Float(-dx * 0.008),
                        deltaPitch: Float(dy * 0.006)
                    )
                } else {
                    // Direct native touch aiming: swipe up/down elevates/depresses, swipe left/right traverses
                    controller.adjustAim(
                        deltaPitch: -dy * 0.16,
                        deltaYaw: dx * 0.18
                    )
                }
            default:
                break
            }
        }

        @MainActor
        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let scnView = gesture.view as? SCNView else { return }
            let pt = gesture.location(in: scnView)
            controller.handleTap(at: pt, in: scnView)
        }

        @MainActor
        @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
            guard controller.cameraMode == .freeOrbit else { return }
            if gesture.state == .changed {
                let delta = Float((1.0 - gesture.scale) * 14.0)
                controller.zoomOrbitCamera(deltaDistance: delta)
                gesture.scale = 1.0
            }
        }
    }
}
