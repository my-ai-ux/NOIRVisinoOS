import SwiftUI
import ARKit
import SceneKit
import WebKit

struct SpatialEngineView: UIViewRepresentable {
    @ObservedObject var handTracker: HandTrackingManager
    @ObservedObject var settings: SystemSettingsStore
    @Binding var openWindows: [SpatialAppModel]
    @Binding var recenterTrigger: Bool
    @Binding var currentFPS: Int
    @Binding var pendingKeyInput: String?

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
        uiView.contentScaleFactor = settings.isMaxPerformanceMode ? UIScreen.main.scale : 1.5
        context.coordinator.isMaxPerf = settings.isMaxPerformanceMode
        context.coordinator.isPCMode = settings.isPCInputMode
        context.coordinator.safetyEnabled = settings.safetyBoundaryEnabled

        // تطبيق حماية المشي: إذا المستخدم مشى بعيداً، افتح الكاميرا الحقيقية فوراً
        let effectiveEnv = settings.isWalkingSafetyTriggered ? .passthrough : settings.environment
        context.coordinator.syncEnvironment(effectiveEnv)
        context.coordinator.syncWindows(openWindows, recenter: recenterTrigger, worldLocked: settings.isWorldLocked6DoF)

        // السحب الحر بالهواء للنافذة النشطة
        if handTracker.dragDelta3D != .zero {
            context.coordinator.dragActiveWindow3D(by: handTracker.dragDelta3D)
        } else if abs(handTracker.scrollDeltaY) > 2 {
            context.coordinator.scrollActiveWebViews(by: handTracker.scrollDeltaY)
        }

        if handTracker.pinchJustTriggered, let cursor = handTracker.cursorPosition, cursor.y <= 0.72 {
            context.coordinator.clickInsideWebViews(at: cursor)
        }

        // إرسال حروف الكيبورد العائم إلى المتصفح
        if let key = pendingKeyInput {
            context.coordinator.injectKeyboardInput(key)
            DispatchQueue.main.async { self.pendingKeyInput = nil }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(handTracker: handTracker, settings: settings, currentFPS: $currentFPS)
    }

    class Coordinator: NSObject, ARSessionDelegate, ARSCNViewDelegate {
        let handTracker: HandTrackingManager
        let settings: SystemSettingsStore
        @Binding var currentFPS: Int
        weak var arView: ARSCNView?
        var isMaxPerf: Bool = false
        var isPCMode: Bool = true
        var safetyEnabled: Bool = true

        private var windowNodes: [UUID: SCNNode] = [:]
        private var webViews: [UUID: WKWebView] = [:]
        private var envSphereNode: SCNNode?
        private var currentEnv: VirtualEnvironment = .passthrough
        private var frameCount = 0
        private var lastFPSTime = CACurrentMediaTime()
        private var anchorWalkPosition: SIMD3<Float>?

        init(handTracker: HandTrackingManager, settings: SystemSettingsStore, currentFPS: Binding<Int>) {
            self.handTracker = handTracker
            self.settings = settings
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

            // فحص حماية المشي (Safety Boundary)
            if safetyEnabled && settings.environment != .passthrough {
                let pos = SIMD3<Float>(frame.camera.transform.columns.3.x,
                                       frame.camera.transform.columns.3.y,
                                       frame.camera.transform.columns.3.z)
                if anchorWalkPosition == nil { anchorWalkPosition = pos }
                let dist = simd_distance(pos, anchorWalkPosition!)
                let walking = dist > 0.65 // إذا تحرك أكثر من 65 سم
                if walking != settings.isWalkingSafetyTriggered {
                    DispatchQueue.main.async { self.settings.isWalkingSafetyTriggered = walking }
                }
            } else {
                anchorWalkPosition = nil
                if settings.isWalkingSafetyTriggered {
                    DispatchQueue.main.async { self.settings.isWalkingSafetyTriggered = false }
                }
            }

            if isMaxPerf || frameCount % 2 == 0 {
                handTracker.processFrame(frame.capturedImage)
            }
        }

        func dragActiveWindow3D(by delta: CGPoint) {
            guard let lastNode = windowNodes.values.first else { return }
            lastNode.position.x += Float(delta.x) * 1.6
            lastNode.position.y -= Float(delta.y) * 1.4
        }

        func injectKeyboardInput(_ key: String) {
            let js: String
            if key == "BACKSPACE" {
                js = "var el=document.activeElement; if(el && el.value!==undefined){ el.value=el.value.slice(0,-1); el.dispatchEvent(new Event('input',{bubbles:true})); }"
            } else if key == "ENTER" {
                js = "var el=document.activeElement; if(el){ el.form ? el.form.submit() : el.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',keyCode:13,bubbles:true})); }"
            } else {
                let escaped = key.replacingOccurrences(of: "'", with: "\\'")
                js = "var el=document.activeElement; if(el && el.value!==undefined){ el.value+='\(escaped)'; el.dispatchEvent(new Event('input',{bubbles:true})); }"
            }
            webViews.values.forEach { $0.evaluateJavaScript(js, completionHandler: nil) }
        }

        func syncEnvironment(_ env: VirtualEnvironment) {
            guard let arView = arView, env != currentEnv else { return }
            currentEnv = env
            envSphereNode?.removeFromParentNode()
            envSphereNode = nil

            guard env != .passthrough else { return }

            let sphere = SCNSphere(radius: 4.5)
            let mat = SCNMaterial()
            mat.diffuse.contents = env.skyColor
            mat.isDoubleSided = true
            sphere.materials = [mat]

            let node = SCNNode(geometry: sphere)
            arView.scene.rootNode.addChildNode(node)
            envSphereNode = node
        }

        func scrollActiveWebViews(by deltaY: CGFloat) {
            for (_, webView) in webViews {
                let offset = webView.scrollView.contentOffset
                webView.scrollView.setContentOffset(CGPoint(x: offset.x, y: max(0, offset.y - deltaY)), animated: false)
            }
        }

        func clickInsideWebViews(at point: CGPoint) {
            let x = point.x * 1280
            let y = point.y * 800
            let js = "var el = document.elementFromPoint(\(x), \(y)); if(el){ el.focus(); el.click(); }"
            webViews.values.forEach { $0.evaluateJavaScript(js, completionHandler: nil) }
        }

        func syncWindows(_ apps: [SpatialAppModel], recenter: Bool, worldLocked: Bool) {
            guard let arView = arView else { return }

            let activeIDs = Set(apps.map { $0.id })
            for (id, node) in windowNodes where !activeIDs.contains(id) {
                node.removeFromParentNode()
                windowNodes.removeValue(forKey: id)
                webViews.removeValue(forKey: id)
            }

            if recenter {
                windowNodes.values.forEach { $0.removeFromParentNode() }
                windowNodes.removeAll()
                anchorWalkPosition = nil
            }

            let parentNode = worldLocked ? arView.scene.rootNode : (arView.pointOfView ?? arView.scene.rootNode)
            let offsets: [Float] = [0.0, -0.78, 0.78]

            for (index, app) in apps.enumerated() {
                if let existingNode = windowNodes[app.id], let plane = existingNode.geometry as? SCNPlane {
                    plane.width = app.width
                    plane.height = app.height
                    continue
                }

                let plane = SCNPlane(width: app.width, height: app.height)
                plane.cornerRadius = 0.032

                let webView = webViews[app.id] ?? {
                    let config = WKWebViewConfiguration()
                    config.allowsInlineMediaPlayback = true
                    if isPCMode {
                        let pcBridgeJS = """
                        window.addEventListener('keydown', function(e) {
                            const keyMap = {'KeyW':[0,-1],'ArrowUp':[0,-1],'KeyS':[0,1],'ArrowDown':[0,1],'KeyA':[-1,0],'ArrowLeft':[-1,0],'KeyD':[1,0],'ArrowRight':[1,0]};
                            if(keyMap[e.code]) {
                                const cx = window.innerWidth/2 + keyMap[e.code][0]*80;
                                const cy = window.innerHeight/2 + keyMap[e.code][1]*80;
                                const el = document.elementFromPoint(cx, cy);
                                if(el) el.dispatchEvent(new TouchEvent('touchstart', {bubbles:true}));
                            }
                            if(e.code === 'Space' || e.code === 'Enter') {
                                const el = document.elementFromPoint(window.innerWidth/2, window.innerHeight/2);
                                if(el) el.click();
                            }
                        });
                        """
                        let script = WKUserScript(source: pcBridgeJS, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
                        config.userContentController.addUserScript(script)
                    }
                    let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1280, height: 800), configuration: config)
                    wv.customUserAgent = isPCMode
                        ? "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
                        : "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148"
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
                let xOffset = index < offsets.count ? offsets[index] : 0

                if !worldLocked {
                    node.position = SCNVector3(xOffset, 0, -0.95)
                    node.eulerAngles.y = -xOffset * 0.45
                } else if let camTransform = arView.session.currentFrame?.camera.transform {
                    var trans = matrix_identity_float4x4
                    trans.columns.3.x = xOffset
                    trans.columns.3.z = -0.95
                    node.simdTransform = simd_mul(camTransform, trans)
                    node.eulerAngles.x = 0
                    node.eulerAngles.z = 0
                    node.eulerAngles.y -= xOffset * 0.45
                }

                parentNode.addChildNode(node)
                windowNodes[app.id] = node
            }
        }
    }
}
