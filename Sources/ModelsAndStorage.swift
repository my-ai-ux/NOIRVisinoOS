import SwiftUI
import AVFoundation

struct SpatialAppModel: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var icon: String
    var colorHex: String
    var url: String
    var isSettingsWindow: Bool = false
    var width: CGFloat = 0.68
    var height: CGFloat = 0.44
}

enum SystemThemeMode: String, CaseIterable {
    case ios27DarkGlass = "زجاجي داكن (iOS 27)"
    case ios27LightGlass = "زجاجي ثلجي"

    var surfaceColor: Color {
        self == .ios27DarkGlass ? Color(red: 0.08, green: 0.08, blue: 0.11) : Color(red: 0.95, green: 0.96, blue: 0.98)
    }
    var textColor: Color {
        self == .ios27DarkGlass ? .white : .black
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
    @Published var dockApps: [SpatialAppModel] {
        didSet { saveApps() }
    }
    @Published var theme: SystemThemeMode = .ios27DarkGlass
    @Published var environment: VirtualEnvironment = .passthrough
    @Published var isSoundMuted: Bool = false
    @Published var isWorldLocked6DoF: Bool = true
    @Published var hideAllHUD: Bool = false
    @Published var showAppLibraryDrawer: Bool = false
    @Published var showVirtualKeyboard: Bool = false

    @Published var glyphStyle: ControllerGlyphStyle = .auto
    @Published var isMaxPerformanceMode: Bool = false
    @Published var isPCInputMode: Bool = true
    @Published var safetyBoundaryEnabled: Bool = true
    @Published var isWalkingSafetyTriggered: Bool = false

    // مكتبة التطبيقات الجاهزة بضغطة زر بدون كتابة روابط
    static let builtInLibrary: [SpatialAppModel] = [
        SpatialAppModel(title: "YouTube", icon: "play.rectangle.fill", colorHex: "#FF0000", url: "https://m.youtube.com"),
        SpatialAppModel(title: "Safari", icon: "safari.fill", colorHex: "#007AFF", url: "https://www.google.com"),
        SpatialAppModel(title: "TikTok", icon: "music.note", colorHex: "#111111", url: "https://www.tiktok.com"),
        SpatialAppModel(title: "X", icon: "bubble.left.fill", colorHex: "#1DA1F2", url: "https://x.com"),
        SpatialAppModel(title: "Instagram", icon: "camera.fill", colorHex: "#E1306C", url: "https://www.instagram.com"),
        SpatialAppModel(title: "Netflix", icon: "film.fill", colorHex: "#E50914", url: "https://www.netflix.com"),
        SpatialAppModel(title: "Shahid", icon: "tv.fill", colorHex: "#00C853", url: "https://shahid.mbc.net"),
        SpatialAppModel(title: "NOIR AI", icon: "sparkles", colorHex: "#A855F7", url: "https://Noir-agent.duckdns.org"),
        SpatialAppModel(title: "Xbox Cloud", icon: "gamecontroller.fill", colorHex: "#107C10", url: "https://www.xbox.com/play"),
        SpatialAppModel(title: "PC Stream", icon: "desktopcomputer", colorHex: "#06B6D4", url: "https://moonlight-stream.org")
    ]

    init() {
        if let data = UserDefaults.standard.data(forKey: "noir_ios27_dock_v1"),
           let decoded = try? JSONDecoder().decode([SpatialAppModel].self, from: data) {
            self.dockApps = decoded
        } else {
            self.dockApps = Array(Self.builtInLibrary.prefix(5))
        }
    }

    func toggleAppInDock(_ app: SpatialAppModel) {
        if let idx = dockApps.firstIndex(where: { $0.title == app.title }) {
            dockApps.remove(at: idx)
        } else {
            dockApps.append(app)
        }
    }

    private func saveApps() {
        if let encoded = try? JSONEncoder().encode(dockApps) {
            UserDefaults.standard.set(encoded, forKey: "noir_ios27_dock_v1")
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

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
