import SwiftUI

@main
struct NOIRVisionApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            MainStereoRootView()
                .preferredColorScheme(.dark)
                .statusBar(hidden: true)
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        return .landscapeRight
    }
}

struct MainStereoRootView: View {
    @StateObject private var handTracker = HandTrackingManager()
    @StateObject private var voiceManager = VoiceAssistantManager()
    @StateObject private var settings = SystemSettingsStore()
    @StateObject private var controllerManager = GameControllerManager()
    @StateObject private var hwMonitor = DeviceHardwareMonitor()

    @State private var openWindows: [SpatialAppModel] = []
    @State private var ipdAdjustment: CGFloat = 0
    @State private var isStereoMode: Bool = true
    @State private var recenterTrigger: Bool = false
    @State private var currentFPS: Int = 120

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            HStack(spacing: isStereoMode ? (10 + ipdAdjustment) : 0) {
                EyeViewport(
                    handTracker: handTracker,
                    voiceManager: voiceManager,
                    settings: settings,
                    controllerManager: controllerManager,
                    hwMonitor: hwMonitor,
                    openWindows: $openWindows,
                    recenterTrigger: $recenterTrigger,
                    currentFPS: $currentFPS
                )

                if isStereoMode {
                    EyeViewport(
                        handTracker: handTracker,
                        voiceManager: voiceManager,
                        settings: settings,
                        controllerManager: controllerManager,
                        hwMonitor: hwMonitor,
                        openWindows: $openWindows,
                        recenterTrigger: $recenterTrigger,
                        currentFPS: $currentFPS
                    )
                }
            }
            .padding(.horizontal, isStereoMode ? 8 : 0)

            if !settings.hideAllHUD {
                VStack {
                    HStack(spacing: 6) {
                        Button(action: { isStereoMode.toggle() }) {
                            Image(systemName: isStereoMode ? "eyeglasses" : "iphone")
                                .font(.system(size: 11, weight: .bold))
                                .padding(7)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        if isStereoMode {
                            Button(action: { ipdAdjustment = max(-25, ipdAdjustment - 3) }) {
                                Text("-").font(.system(size: 12, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            Text("IPD").font(.system(size: 8.5, weight: .bold)).opacity(0.75)
                            Button(action: { ipdAdjustment = min(40, ipdAdjustment + 3) }) {
                                Text("+").font(.system(size: 12, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                        }
                        Spacer()
                        Button(action: {
                            recenterTrigger = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { recenterTrigger = false }
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "scope")
                                Text("توسيط")
                            }
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    Spacer()
                }
            }
        }
        .onAppear {
            voiceManager.onCommandDetected = { command in
                handleVoiceCommand(command)
            }
        }
    }

    private func handleVoiceCommand(_ command: VoiceCommand) {
        withAnimation(.spring()) {
            switch command {
            case .openApp(let name):
                if name == "الإعدادات" {
                    let settingsApp = SpatialAppModel(
                        title: "الإعدادات",
                        icon: "gearshape.fill",
                        colorHex: "#6B7280",
                        url: "noir://settings",
                        isSettingsWindow: true,
                        width: 0.72,
                        height: 0.48
                    )
                    if !openWindows.contains(where: { $0.isSettingsWindow }) {
                        if openWindows.count >= 3 { openWindows.removeFirst() }
                        openWindows.append(settingsApp)
                    }
                    return
                }
                let allAvailable = settings.dockApps + SystemSettingsStore.builtInLibrary
                if let found = allAvailable.first(where: { $0.title.lowercased().contains(name.lowercased()) }),
                   !openWindows.contains(where: { $0.title == found.title }) {
                    if openWindows.count >= 3 { openWindows.removeFirst() }
                    openWindows.append(found)
                }
            case .closeAll:
                openWindows.removeAll()
            case .recenter:
                recenterTrigger = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { recenterTrigger = false }
            case .setEnvironment(let env):
                settings.environment = env
                settings.updateAmbientAudio()
            case .hideHUD:
                settings.hideAllHUD = true
            case .showHUD:
                settings.hideAllHUD = false
            }
        }
    }
}
