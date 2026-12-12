import SwiftUI
import Network

class DeviceHardwareMonitor: ObservableObject {
    @Published var timeString: String = ""
    @Published var batteryLevel: Int = 100
    @Published var isCharging: Bool = false
    @Published var isWifiConnected: Bool = true
    @Published var isCellularConnected: Bool = true

    private let monitor = NWPathMonitor()
    private var timer: Timer?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        updateStatus()

        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.updateStatus()
        }

        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isWifiConnected = path.usesInterfaceType(.wifi)
                self?.isCellularConnected = path.status == .satisfied
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.noir.network"))
    }

    func updateStatus() {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        timeString = formatter.string(from: Date())

        let level = UIDevice.current.batteryLevel
        batteryLevel = level < 0 ? 100 : Int(level * 100)
        let state = UIDevice.current.batteryState
        isCharging = (state == .charging || state == .full)
    }
}

struct SystemStatusBarView: View {
    @ObservedObject var hwMonitor: DeviceHardwareMonitor
    @ObservedObject var controllerManager: GameControllerManager
    @ObservedObject var settings: SystemSettingsStore

    var body: some View {
        let glyphs = controllerManager.activeGlyphs(override: settings.glyphStyle)

        HStack(spacing: 8) {
            // 1. الساعة
            Text(hwMonitor.timeString)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))

            Divider().frame(height: 10)

            // 2. الأبراج والواي فاي
            HStack(spacing: 4) {
                Image(systemName: hwMonitor.isCellularConnected ? "cellularbars" : "antenna.radiowaves.left.and.right.slash")
                    .font(.system(size: 9))
                Image(systemName: hwMonitor.isWifiConnected ? "wifi" : "wifi.slash")
                    .font(.system(size: 9))
            }

            // 3. بطارية الجوال (أحمر إذا أقل من 20% + أيقونة شحن إذا مشبوك)
            HStack(spacing: 3) {
                Image(systemName: hwMonitor.isCharging ? "battery.100.bolt" : (hwMonitor.batteryLevel <= 20 ? "battery.25" : "battery.75"))
                    .font(.system(size: 10))
                    .foregroundColor(hwMonitor.isCharging ? .green : (hwMonitor.batteryLevel <= 20 ? .red : settings.theme.textColor))
                Text("\(hwMonitor.batteryLevel)%")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundColor(hwMonitor.batteryLevel <= 20 && !hwMonitor.isCharging ? .red : settings.theme.textColor)
            }

            // 4. أيقونة يد التحكم + بطاريتها + عرض الأزرار (سوني أو إكسبوكس)
            if controllerManager.isControllerConnected {
                Divider().frame(height: 10)
                HStack(spacing: 3) {
                    Image(systemName: "gamecontroller.fill")
                        .font(.system(size: 9.5))
                        .foregroundColor(.purple)
                    Text("\(glyphs.a)\(glyphs.b)\(glyphs.x)\(glyphs.y)")
                        .font(.system(size: 8.5, weight: .heavy))
                        .foregroundColor(.purple)
                    if let cBat = controllerManager.controllerBatteryLevel {
                        Text("\(cBat)%")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(cBat <= 20 ? .red : .green)
                    }
                }
            }

            // 5. أيقونة الماوس والكيبورد إذا مشبوكين
            if controllerManager.isMouseConnected {
                Image(systemName: "computermouse.fill")
                    .font(.system(size: 9.5))
                    .foregroundColor(.cyan)
            }
            if controllerManager.isKeyboardConnected {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 9.5))
                    .foregroundColor(.cyan)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(settings.theme.surfaceColor.opacity(0.88), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.2), lineWidth: 0.7))
        .foregroundColor(settings.theme.textColor)
    }
}
