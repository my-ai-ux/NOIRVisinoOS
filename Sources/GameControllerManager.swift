import Foundation
import GameController
import Combine

class GameControllerManager: ObservableObject {
    @Published var isControllerConnected = false
    @Published var controllerName = ""
    @Published var detectedBrand: ControllerGlyphStyle = .xbox
    @Published var controllerBatteryLevel: Int? = nil
    @Published var isControllerCharging = false

    @Published var isMouseConnected = false
    @Published var isKeyboardConnected = false

    @Published var stickCursorOffset: CGPoint = .zero
    @Published var buttonAPressed = false
    @Published var buttonBPressed = false
    @Published var lastPressedGlyph: String = ""

    init() {
        NotificationCenter.default.addObserver(self, selector: #selector(deviceConnected), name: .GCControllerDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(deviceDisconnected), name: .GCControllerDidDisconnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mouseConnected), name: .GCMouseDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(mouseDisconnected), name: .GCMouseDidDisconnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardConnected), name: .GCKeyboardDidConnect, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardDisconnected), name: .GCKeyboardDidDisconnect, object: nil)

        if let current = GCController.controllers().first { setupController(current) }
        isMouseConnected = !GCMouse.mice().isEmpty
        isKeyboardConnected = GCKeyboard.coalesced != nil
    }

    @objc private func deviceConnected(_ note: Notification) {
        if let controller = note.object as? GCController { setupController(controller) }
    }

    @objc private func deviceDisconnected(_ note: Notification) {
        DispatchQueue.main.async {
            self.isControllerConnected = false
            self.controllerBatteryLevel = nil
        }
    }

    @objc private func mouseConnected(_ note: Notification) {
        DispatchQueue.main.async { self.isMouseConnected = true }
    }

    @objc private func mouseDisconnected(_ note: Notification) {
        DispatchQueue.main.async { self.isMouseConnected = false }
    }

    @objc private func keyboardConnected(_ note: Notification) {
        DispatchQueue.main.async { self.isKeyboardConnected = true }
    }

    @objc private func keyboardDisconnected(_ note: Notification) {
        DispatchQueue.main.async { self.isKeyboardConnected = false }
    }

    private func setupController(_ controller: GCController) {
        DispatchQueue.main.async {
            self.isControllerConnected = true
            self.controllerName = controller.vendorName ?? "Controller"
            let lowerName = self.controllerName.lowercased()

            if controller.extendedGamepad is GCDualSenseGamepad ||
               controller.extendedGamepad is GCDualShockGamepad ||
               lowerName.contains("sony") || lowerName.contains("dualsense") || lowerName.contains("dualshock") {
                self.detectedBrand = .playstation
            } else {
                self.detectedBrand = .xbox
            }

            if let battery = controller.battery {
                self.controllerBatteryLevel = Int(battery.batteryLevel * 100)
                self.isControllerCharging = (battery.batteryState == .charging)
            }
        }

        controller.extendedGamepad?.valueChangedHandler = { [weak self] gamepad, element in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.stickCursorOffset = CGPoint(
                    x: CGFloat(gamepad.leftThumbstick.xAxis.value),
                    y: CGFloat(-gamepad.leftThumbstick.yAxis.value)
                )
                self.buttonAPressed = gamepad.buttonA.isPressed
                self.buttonBPressed = gamepad.buttonB.isPressed

                if gamepad.buttonA.isPressed { self.lastPressedGlyph = "A" }
                else if gamepad.buttonB.isPressed { self.lastPressedGlyph = "B" }
                else if gamepad.buttonX.isPressed { self.lastPressedGlyph = "X" }
                else if gamepad.buttonY.isPressed { self.lastPressedGlyph = "Y" }
            }
        }
    }

    func activeGlyphs(override: ControllerGlyphStyle) -> (a: String, b: String, x: String, y: String) {
        let style = (override == .auto) ? detectedBrand : override
        if style == .playstation {
            return ("✕", "○", "□", "△")
        } else {
            return ("A", "B", "X", "Y")
        }
    }
}
