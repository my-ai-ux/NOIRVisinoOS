import SwiftUI
import AVFoundation

struct SpatialAppModel: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var icon: String
    var url: String
    var width: CGFloat = 0.65
    var height: CGFloat = 0.40
}

enum SystemThemeMode: String, CaseIterable {
    case charcoalGlass = "داكن فحمي"
    case frostedLight = "أبيض زجاجي"

    var surfaceColor: Color {
        self == .charcoalGlass ? Color(red: 0.11, green: 0.11, blue: 0.14) : Color(red: 0.94, green: 0.95, blue: 0.97)
    }
    var textColor: Color {
        self == .charcoalGlass ? .white : .black
    }
}

enum ControllerGlyphStyle: String, CaseIterable {
    case auto = "تلقائي"
    case playstation = "سوني (✕ ○ □ △)"
    case xbox = "إكسبوكس (A B X Y)"
}

enum VirtualEnvironment: String, CaseIterable, Identifiable {
    case passthrough = "الغرفة الحقيقية (AR)"
    case rainNight = "مطر ليلي 🌧️"
    case spaceNebula = "فضاء نوير 🌌"
    case oceanBreeze = "شاطئ هادئ 🌊"
    case pureVoid = "سكون فحمي 🌑"

    var id: String { rawValue }

    var skyColor: UIColor {
        switch self {
        case .passthrough: return .clear
        case .rainNight: return UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 1.0)
        case .spaceNebula: return UIColor(red: 0.08, green: 0.03, blue: 0.16, alpha: 1.0)
        case .oceanBreeze: return UIColor(red: 0.04, green: 0.16, blue: 0.22, alpha: 1.0)
        case .pureVoid: return UIColor(red: 0.09, green: 0.09, blue: 0.11, alpha: 1.0)
        }
    }
}

class SystemSettingsStore: ObservableObject {
    @Published var customApps: [SpatialAppModel] {
        didSet { saveApps() }
    }
    @Published var theme: SystemThemeMode = .charcoalGlass
    @Published var environment: VirtualEnvironment = .passthrough
    @Published var isSoundMuted: Bool = false
    @Published var isWorldLocked6DoF: Bool = true
    @Published var hideAllHUD: Bool = false
    @Published var showSettingsWindow: Bool = false
    @Published var showAddAppModal: Bool = false
    @Published var showVirtualKeyboard: Bool = false

    @Published var glyphStyle: ControllerGlyphStyle = .auto
    @Published var isMaxPerformanceMode: Bool = false
    @Published var isPCInputMode: Bool = true
    @Published var safetyBoundaryEnabled: Bool = true
    @Published var isWalkingSafetyTriggered: Bool = false

    init() {
        if let data = UserDefaults.standard.data(forKey: "noir_dock_apps_v3"),
           let decoded = try? JSONDecoder().decode([SpatialAppModel].self, from: data) {
            self.customApps = decoded
        } else {
            self.customApps = [
                SpatialAppModel(title: "Safari", icon: "safari.fill", url: "https://www.google.com"),
                SpatialAppModel(title: "YouTube", icon: "play.rectangle.fill", url: "https://m.youtube.com"),
                SpatialAppModel(title: "NOIR AI", icon: "sparkles", url: "https://Noir-agent.duckdns.org"),
                SpatialAppModel(title: "Cloud Games", icon: "gamecontroller.fill", url: "https://www.xbox.com/play"),
                SpatialAppModel(title: "PC Stream", icon: "desktopcomputer", url: "https://moonlight-stream.org")
            ]
        }
    }

    func addApp(title: String, icon: String, url: String) {
        var cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanURL.hasPrefix("http") { cleanURL = "https://\(cleanURL)" }
        customApps.append(SpatialAppModel(title: title, icon: icon, url: cleanURL))
    }

    func removeApp(_ app: SpatialAppModel) {
        customApps.removeAll { $0.id == app.id }
    }

    private func saveApps() {
        if let encoded = try? JSONEncoder().encode(customApps) {
            UserDefaults.standard.set(encoded, forKey: "noir_dock_apps_v3")
        }
    }

    func updateAmbientAudio() {
        SoundGenerator.shared.stop()
        guard environment != .passthrough && environment != .pureVoid && !isSoundMuted else { return }
        SoundGenerator.shared.startAmbient(for: environment)
    }
}

class SoundGenerator {
    static let shared = SoundGenerator()
    private var engine = AVAudioEngine()
    private var playerNode = AVAudioPlayerNode()
    private var isPlaying = false

    func startAmbient(for env: VirtualEnvironment) {
        stop()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let frameCount = AVAudioFrameCount(44100 * 2)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        let data = buffer.floatChannelData![0]
        var lastOut: Float = 0.0
        let damping: Float = (env == .rainNight) ? 0.18 : 0.05

        for i in 0..<Int(frameCount) {
            let white = Float.random(in: -1...1)
            lastOut = (lastOut + (damping * white)) / (1.0 + damping)
            data[i] = lastOut * 0.15
        }

        engine.attach(playerNode)
        engine.connect(playerNode, to: engine.mainMixerNode, format: format)
        try? engine.start()
        playerNode.scheduleBuffer(buffer, at: nil, options: .loops)
        playerNode.play()
        isPlaying = true
    }

    func stop() {
        if isPlaying {
            playerNode.stop()
            engine.stop()
            isPlaying = false
        }
    }
}
