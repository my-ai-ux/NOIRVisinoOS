import SwiftUI
import ARKit
import SceneKit
import WebKit

struct SpatialEngineView: UIViewRepresentable {
    @ObservedObject var handTracker: HandTrackingManager
    @Binding var openWindows: [SpatialAppModel]
    @Binding var recenterTrigger: Bool
    @Binding var cinemaMode: Bool
    @Binding var currentFPS: Int

    func makeUIView(context: Context) -> ARSCNView {
        let arView = ARSCNView()
        arView.session.delegate = context.coordinator
        arView.delegate = context.coordinator

        let maxFPS = UIScreen.main.maximumFramesPerSecond
        arView.preferredFramesPerSecond = max(maxFPS, 120)
        arView.antialiasingMode = .multisampling4X
        arView.automaticallyUpdatesLighting = false

        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])

        context.coordinator.arView = arView
        return arView
    }

    func updateUIView(_ uiView: ARSCNView, context: Context) {
        context.coordinator.syncWindows(openWindows, recenter: recenterTrigger, cinema: cinemaMode)
        if abs(handTracker.scrollDeltaY) > 2 {
            context.coordinator.scrollActiveWebViews(by: handTracker.scrollDeltaY)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(handTracker: handTracker, currentFPS: $currentFPS)
    }

    class Coordinator: NSObject, ARSessionDelegate, ARSCNViewDelegate {
        let handTracker: HandTrackingManager
        @Binding var currentFPS: Int
        weak var arView: ARSCNView?
        private var windowNodes: [UUID: SCNNode] = [:]
        private var webViews: [UUID: WKWebView] = [:]
        private var cinemaSphere: SCNNode?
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
            if frameCount % 2 == 0 {
                handTracker.processFrame(frame.capturedImage)
            }
        }

        func scrollActiveWebViews(by deltaY: CGFloat) {
            for (_, webView) in webViews {
                let currentOffset = webView.scrollView.contentOffset
                let newY = max(0, currentOffset.y - deltaY)
                webView.scrollView.setContentOffset(CGPoint(x: currentOffset.x, y: newY), animated: false)
            }
        }

        func syncWindows(_ apps: [SpatialAppModel], recenter: Bool, cinema: Bool) {
            guard let arView = arView else { return }

            // 1. إدارة وضع السينما (تعتيم الغرفة)
            if cinema && cinemaSphere == nil {
                let sphere = SCNSphere(radius: 3.0)
                let mat = SCNMaterial()
                mat.diffuse.contents = UIColor.black.withAlphaComponent(0.82)
                mat.isDoubleSided = true
                sphere.materials = [mat]
                let node = SCNNode(geometry: sphere)
                arView.scene.rootNode.addChildNode(node)
                cinemaSphere = node
            } else if !cinema, let existing = cinemaSphere {
                existing.removeFromParentNode()
                cinemaSphere = nil
            }

            // 2. حذف النوافذ المغلقة
            let activeIDs = Set(apps.map { $0.id })
            for (id, node) in windowNodes where !activeIDs.contains(id) {
                node.removeFromParentNode()
                windowNodes.removeValue(forKey: id)
                webViews.removeValue(forKey: id)
            }

            if recenter {
                windowNodes.values.forEach { $0.removeFromParentNode() }
                windowNodes.removeAll()
            }

            // 3. توزيع النوافذ في قوس دائري حول المستخدم (مثل Apple Vision Pro)
            let offsets: [Float] = [0.0, -0.75, 0.75]
            for (index, app) in apps.enumerated() {
                if windowNodes[app.id] == nil {
                    let scale: CGFloat = cinema ? 1.35 : 1.0
                    let plane = SCNPlane(width: 0.65 * scale, height: 0.40 * scale)
                    plane.cornerRadius = 0.03

                    let webView = webViews[app.id] ?? {
                        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 640))
                        if let url = URL(string: app.url) { wv.load(URLRequest(url: url)) }
                        webViews[app.id] = wv
                        return wv
                    }()

                    let mat = SCNMaterial()
                    mat.diffuse.contents = webView
                    mat.isDoubleSided = true
                    mat.lightingModel = .constant
                    plane.materials = [mat]

                    let node = SCNNode(geometry: plane)
                    if let camTransform = arView.session.currentFrame?.camera.transform {
                        var trans = matrix_identity_float4x4
                        let xOffset = index < offsets.count ? offsets[index] : 0
                        trans.columns.3.x = xOffset
                        trans.columns.3.z = -0.95
                        node.simdTransform = simd_mul(camTransform, trans)
                        node.eulerAngles.x = 0
                        node.eulerAngles.z = 0
                        node.eulerAngles.y -= xOffset * 0.45 // انحناء خفيف نحو عين المستخدم
                    }

                    arView.scene.rootNode.addChildNode(node)
                    windowNodes[app.id] = node
                }
            }
        }
    }
}
