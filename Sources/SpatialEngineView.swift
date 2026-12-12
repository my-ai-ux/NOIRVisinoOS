import SwiftUI
import ARKit
import SceneKit
import WebKit

struct SpatialEngineView: UIViewRepresentable {
    @ObservedObject var handTracker: HandTrackingManager
    @Binding var activeApp: SpatialAppModel?
    @Binding var recenterTrigger: Bool
    @Binding var currentFPS: Int

    func makeUIView(context: Context) -> ARSCNView {
        let arView = ARSCNView()
        arView.session.delegate = context.coordinator
        arView.delegate = context.coordinator

        // تفعيل أقصى معدل إطارات تدعمه الشاشة (120Hz / 144Hz)
        let maxFPS = UIScreen.main.maximumFramesPerSecond
        arView.preferredFramesPerSecond = max(maxFPS, 120)
        arView.antialiasingMode = .multisampling4X
        arView.automaticallyUpdatesLighting = false

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.personSegmentationWithDepth) {
            config.frameSemantics.insert(.personSegmentationWithDepth)
        }
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        context.coordinator.arView = arView
        return arView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.updateSpatialWindow(for: activeApp, recenter: recenterTrigger)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(handTracker: handTracker, currentFPS: $currentFPS)
    }

    class Coordinator: NSObject, ARSessionDelegate, ARSCNViewDelegate {
        let handTracker: HandTrackingManager
        @Binding var currentFPS: Int
        weak var arView: ARSCNView?
        private var windowNode: SCNNode?
        private var currentAppID: UUID?
        private var frameCount = 0
        private var lastFPSTime = CACurrentMediaTime()

        init(handTracker: HandTrackingManager, currentFPS: Binding<Int>) {
            self.handTracker = handTracker
            self._currentFPS = currentFPS
        }

        func session(_ session: ARSession, didUpdate frame: ARFrame) {
            frameCount += 1
            let now = CACurrentMediaTime()
            if now - lastFPSTime >= 1.0 {
                let fps = frameCount
                frameCount = 0
                lastFPSTime = now
                DispatchQueue.main.async { self.currentFPS = fps }
            }

            // تتبع اليد كل إطارين لتوفير طاقة المعالج للـ 120Hz
            if frameCount % 2 == 0 {
                handTracker.processFrame(frame.capturedImage)
            }
        }

        func updateSpatialWindow(for app: SpatialAppModel?, recenter: Bool) {
            guard let arView = arView else { return }

            guard let app = app else {
                windowNode?.removeFromParentNode()
                windowNode = nil
                currentAppID = nil
                return
            }

            if currentAppID != app.id || recenter || windowNode == nil {
                windowNode?.removeFromParentNode()
                currentAppID = app.id

                // إنشاء نافذة 3D زجاجية حقيقية تطفو في الغرفة
                let plane = SCNPlane(width: 0.68, height: 0.42)
                plane.cornerRadius = 0.035

                let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 640))
                if let url = URL(string: app.url) {
                    webView.load(URLRequest(url: url))
                }

                let material = SCNMaterial()
                material.diffuse.contents = webView
                material.isDoubleSided = true
                material.lightingModel = .constant
                plane.materials = [material]

                let node = SCNNode(geometry: plane)

                // وضع النافذة أمام نظر المستخدم بـ 0.95 متر وتثبيتها بالفضاء
                if let cameraTransform = arView.session.currentFrame?.camera.transform {
                    var translation = matrix_identity_float4x4
                    translation.columns.3.z = -0.95
                    let finalTransform = simd_mul(cameraTransform, translation)
                    node.simdTransform = finalTransform
                    // توجيه النافذة نحو المستخدم أفقياً
                    node.eulerAngles.x = 0
                    node.eulerAngles.z = 0
                }

                arView.scene.rootNode.addChildNode(node)
                self.windowNode = node
            }
        }
    }
}
