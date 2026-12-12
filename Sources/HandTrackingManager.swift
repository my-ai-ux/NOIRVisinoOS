import Foundation
import Vision
import CoreImage

class HandTrackingManager: ObservableObject {
    @Published var cursorPosition: CGPoint?
    @Published var isPinching: Bool = false
    @Published var pinchJustTriggered: Bool = false

    private let handPoseRequest = VNDetectHumanHandPoseRequest()
    private let processingQueue = DispatchQueue(label: "com.noir.handtracking.gpu", qos: .userInteractive)
    private var isProcessing = false
    private var wasPinching = false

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
                self.wasPinching = currentlyPinching

                // تنعيم حركة المؤشر (Smoothing) لمنع الاهتزاز
                let rawX = 1.0 - indexTip.location.y
                let rawY = 1.0 - indexTip.location.x

                DispatchQueue.main.async {
                    if let prev = self.cursorPosition {
                        let smoothX = prev.x * 0.35 + rawX * 0.65
                        let smoothY = prev.y * 0.35 + rawY * 0.65
                        self.cursorPosition = CGPoint(x: smoothX, y: smoothY)
                    } else {
                        self.cursorPosition = CGPoint(x: rawX, y: rawY)
                    }
                    self.isPinching = currentlyPinching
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
