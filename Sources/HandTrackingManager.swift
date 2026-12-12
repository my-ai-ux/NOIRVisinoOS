import Foundation
import Vision
import CoreImage

class HandTrackingManager: ObservableObject {
    @Published var cursorPosition: CGPoint?
    @Published var isPinching: Bool = false
    @Published var pinchJustTriggered: Bool = false
    @Published var scrollDeltaY: CGFloat = 0
    @Published var dragDelta3D: CGPoint = .zero

    private let handPoseRequest = VNDetectHumanHandPoseRequest()
    private let processingQueue = DispatchQueue(label: "com.noir.hand.gpu", qos: .userInteractive)
    private var isProcessing = false
    private var wasPinching = false
    private var lastPinchPoint: CGPoint?
    private var pinchFrameCount = 0

    init() {
        handPoseRequest.maximumHandCount = 1
    }

    func processFrame(_ pixelBuffer: CVPixelBuffer) {
        guard !isProcessing else { return }
        isProcessing = true

        processingQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.isProcessing = false }

            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
            do {
                try handler.perform([self.handPoseRequest])
                guard let observation = self.handPoseRequest.results?.first else {
                    DispatchQueue.main.async {
                        self.cursorPosition = nil
                        self.isPinching = false
                        self.wasPinching = false
                        self.lastPinchPoint = nil
                        self.pinchFrameCount = 0
                        self.dragDelta3D = .zero
                    }
                    return
                }

                let indexTip = try observation.recognizedPoint(.indexTip)
                let thumbTip = try observation.recognizedPoint(.thumbTip)
                guard indexTip.confidence > 0.55 && thumbTip.confidence > 0.55 else { return }

                let distance = hypot(indexTip.location.x - thumbTip.location.x,
                                     indexTip.location.y - thumbTip.location.y)
                let currentlyPinching = distance < 0.042
                let justClicked = currentlyPinching && !self.wasPinching

                let rawX = 1.0 - indexTip.location.y
                let rawY = 1.0 - indexTip.location.x
                let currentPt = CGPoint(x: rawX, y: rawY)

                var deltaY: CGFloat = 0
                var drag3D: CGPoint = .zero

                if currentlyPinching {
                    self.pinchFrameCount += 1
                    if let prevPt = self.lastPinchPoint {
                        deltaY = (rawY - prevPt.y) * 800
                        // إذا استمر المستخدم بالضم لأكثر من 6 إطارات يعتبر سحب حر للنافذة بالهواء
                        if self.pinchFrameCount > 6 {
                            drag3D = CGPoint(x: rawX - prevPt.x, y: rawY - prevPt.y)
                        }
                    }
                    self.lastPinchPoint = currentPt
                } else {
                    self.pinchFrameCount = 0
                    self.lastPinchPoint = nil
                }

                self.wasPinching = currentlyPinching

                DispatchQueue.main.async {
                    if let prev = self.cursorPosition {
                        self.cursorPosition = CGPoint(x: prev.x * 0.3 + rawX * 0.7,
                                                      y: prev.y * 0.3 + rawY * 0.7)
                    } else {
                        self.cursorPosition = currentPt
                    }
                    self.isPinching = currentlyPinching
                    self.scrollDeltaY = deltaY
                    self.dragDelta3D = drag3D
                    if justClicked {
                        self.pinchJustTriggered = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            self.pinchJustTriggered = false
                        }
                    }
                }
            } catch {}
        }
    }
}
