import Foundation
import Vision
import CoreImage

class HandTrackingManager: ObservableObject {
    @Published var cursorPosition: CGPoint?
    @Published var isPinching: Bool = false
    @Published var pinchJustTriggered: Bool = false
    @Published var scrollDeltaY: CGFloat = 0

    private let handPoseRequest = VNDetectHumanHandPoseRequest()
    private let processingQueue = DispatchQueue(label: "com.noir.hand.gpu", qos: .userInteractive)
    private var isProcessing = false
    private var wasPinching = false
    private var lastPinchY: CGFloat?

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
                        self.lastPinchY = nil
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

                var deltaY: CGFloat = 0
                if currentlyPinching, let prevY = self.lastPinchY {
                    deltaY = (rawY - prevY) * 800
                }
                self.lastPinchY = currentlyPinching ? rawY : nil
                self.wasPinching = currentlyPinching

                DispatchQueue.main.async {
                    if let prev = self.cursorPosition {
                        self.cursorPosition = CGPoint(x: prev.x * 0.3 + rawX * 0.7,
                                                      y: prev.y * 0.3 + rawY * 0.7)
                    } else {
                        self.cursorPosition = CGPoint(x: rawX, y: rawY)
                    }
                    self.isPinching = currentlyPinching
                    self.scrollDeltaY = deltaY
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
