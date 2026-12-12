import SwiftUI

@main
struct NOIRVisionApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .statusBarHidden(true)
        }
    }
}

struct ContentView: View {
    @StateObject private var handTracker = HandTrackingManager()
    @StateObject private var voiceManager = VoiceAssistantManager()
    @StateObject private var settings = SystemSettingsStore()
    @StateObject private var controllerManager = GameControllerManager()
    @StateObject private var hwMonitor = DeviceHardwareMonitor()

    @State private var openWindows: [SpatialAppModel] = []
    @State private var isStereoMode: Bool = true
    @State private var recenterTrigger: Bool = false
    @State private var currentFPS: Int = 120
    @State private var ipdSpacing: CGFloat = 4.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isStereoMode {
                HStack(spacing: ipdSpacing) {
                    EyeViewport(handTracker: handTracker, voiceManager: voiceManager, settings: settings, controllerManager: controllerManager, hwMonitor: hwMonitor, openWindows: $openWindows, recenterTrigger: $recenterTrigger, currentFPS: $currentFPS)
                    EyeViewport(handTracker: handTracker, voiceManager: voiceManager, settings: settings, controllerManager: controllerManager, hwMonitor: hwMonitor, openWindows: $openWindows, recenterTrigger: $recenterTrigger, currentFPS: $currentFPS)
                }
                .padding(.horizontal, ipdSpacing / 2)
                .ignoresSafeArea()
            } else {
                EyeViewport(handTracker: handTracker, voiceManager: voiceManager, settings: settings, controllerManager: controllerManager, hwMonitor: hwMonitor, openWindows: $openWindows, recenterTrigger: $recenterTrigger, currentFPS: $currentFPS)
                    .ignoresSafeArea()
            }

            if !settings.hideAllHUD {
                VStack {
                    HStack {
                        if isStereoMode {
                            HStack(spacing: 6) {
                                Button(action: { ipdSpacing = max(0, ipdSpacing - 4) }) {
                                    Image(systemName: "minus.magnifyingglass").foregroundColor(.white)
                                }
                                Text("IPD").font(.system(size: 9, weight: .bold)).foregroundColor(.white)
                                Button(action: { ipdSpacing = min(40, ipdSpacing + 4) }) {
                                    Image(systemName: "plus.magnifyingglass").foregroundColor(.white)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.leading, 16)
                        }
                        Spacer()
                        Button(action: { isStereoMode.toggle() }) {
                            Image(systemName: isStereoMode ? "eyeglasses" : "iphone")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .padding(9)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .padding(.trailing, 16)
                    }
                    .padding(.top, 12)
                    Spacer()
                }
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            setupVoiceCommands()
            voiceManager.requestPermissionsAndStart()
        }
        .onChange(of: controllerManager.buttonBPressed) { _, pressed in
            if pressed && !openWindows.isEmpty {
                openWindows.removeLast()
            }
        }
    }

    private func setupVoiceCommands() {
        voiceManager.onCommandExecuted = { action in
            switch action {
            case .openApp(let name):
                if let found = settings.customApps.first(where: { $0.title.lowercased().contains(name.lowercased()) }),
                   !openWindows.contains(where: { $0.id == found.id }) {
                    openWindows.append(found)
                }
            case .searchWeb(let query):
                if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                    openWindows.append(SpatialAppModel(title: "بحث", icon: "magnifyingglass", url: "https://www.google.com/search?q=\(encoded)"))
                }
            case .toggleCinema(let enabled):
                settings.environment = enabled ? .rainNight : .passthrough
                settings.updateAmbientAudio()
            case .toggleHeadLock(let locked):
                settings.isWorldLocked6DoF = !locked
                recenterTrigger.toggle()
            case .closeAll:
                openWindows.removeAll()
            case .recenterWindows:
                recenterTrigger.toggle()
            }
        }
    }
}
