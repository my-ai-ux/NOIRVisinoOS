import Foundation
import GameController

class GameControllerManager: ObservableObject {
    @Published var isControllerConnected = false
    @Published var controllerName = ""
    @Published var stickCursorOffset: CGPoint = .zero
    @Published var buttonAPressed = false
    @Published var buttonBPressed = false

    init() {
        NotificationCenter.default.addObserver(self, selector: #selector(controllerDidConnect), name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(controllerDidDisconnect), name: .GCControllerDidDisconnect, object: nil)
        if let current = GCController.controllers().first {
            setupController(current)
        }
    }

    @objc private func controllerDidConnect(_ notification: Notification) {
        if let controller = notification.object as? GCController {
            setupController(controller)
        }
    }

    @objc private func controllerDidDisconnect(_ notification: Notification) {
        DispatchQueue.main.async {
            self.isControllerConnected = false
            self.controllerName = ""
        }
    }

    private func setupController(_ controller: GCController) {
        DispatchQueue.main.async {
            self.isControllerConnected = true
            self.controllerName = controller.vendorName ?? "Bluetooth Gamepad"
        }

        controller.extendedGamepad?.valueChangedHandler = { [weak self] gamepad, element in
            guard let self = self else { return }
            DispatchQueue.main.async {
                // العصا اليسرى تحرك المؤشر بالفضاء
                let x = CGFloat(gamepad.leftThumbstick.xAxis.value)
                let y = CGFloat(gamepad.leftThumbstick.yAxis.value)
                self.stickCursorOffset = CGPoint(x: x, y: -y)

                // زر X في السوني (Button A) للنقر
                self.buttonAPressed = gamepad.buttonA.isPressed
                // زر O في السوني (Button B) للرجوع/الإغلاق
                self.buttonBPressed = gamepad.buttonB.isPressed
            }
        }
    }
}
