import SwiftUI

struct SpatialAppModel: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let icon: String
    let url: String
}

@main
struct NOIRVisionApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}

struct ContentView: View {
    @StateObject private var handTracker = HandTrackingManager()
    @StateObject private var voiceManager = VoiceAssistantManager()

    @State private var apps: [SpatialAppModel] = [
        SpatialAppModel(title: "Safari", icon: "safari.fill", url: "https://www.google.com"),
        SpatialAppModel(title: "YouTube", icon: "play.rectangle.fill", url: "https://m.youtube.com"),
        SpatialAppModel(title: "NOIR AI", icon: "sparkles", url: "https://Noir-agent.duckdns.org"),
        SpatialAppModel(title: "X", icon: "bubble.left.and.bubble.right.fill", url: "https://x.com")
    ]

    @State private var openWindows: [SpatialAppModel] = []
    @State private var isStereoMode: Bool = true
    @State private var cinemaMode: Bool = false
    @State private var headLockMode: Bool = false
    @State private var recenterTrigger: Bool = false
    @State private var currentFPS: Int = 120
    @State private var ipdSpacing: CGFloat = 4.0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if isStereoMode {
                HStack(spacing: ipdSpacing) {
                    EyeViewport(handTracker: handTracker, voiceManager: voiceManager, apps: apps, openWindows: $openWindows, recenterTrigger: $recenterTrigger, cinemaMode: $cinemaMode, headLockMode: $headLockMode, currentFPS: $currentFPS)
                    EyeViewport(handTracker: handTracker, voiceManager: voiceManager, apps: apps, openWindows: $openWindows, recenterTrigger: $recenterTrigger, cinemaMode: $cinemaMode, headLockMode: $headLockMode, currentFPS: $currentFPS)
                }
                .padding(.horizontal, ipdSpacing / 2)
                .ignoresSafeArea()
            } else {
                EyeViewport(handTracker: handTracker, voiceManager: voiceManager, apps: apps, openWindows: $openWindows, recenterTrigger: $recenterTrigger, cinemaMode: $cinemaMode, headLockMode: $headLockMode, currentFPS: $currentFPS)
                    .ignoresSafeArea()
            }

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
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            setupVoiceCommands()
            voiceManager.requestPermissionsAndStart()
        }
        .onChange(of: handTracker.pinchJustTriggered) { _, clicked in
            if clicked, let cursor = handTracker.cursorPosition {
                handleHandPinch(at: cursor)
            }
        }
    }

    private func setupVoiceCommands() {
        voiceManager.onCommandExecuted = { action in
            switch action {
            case .openApp(let name):
                if let found = apps.first(where: { $0.title.lowercased() == name.lowercased() }),
                   !openWindows.contains(where: { $0.title == found.title }) {
                    openWindows.append(found)
                }
            case .searchWeb(let query):
                if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                    openWindows.append(SpatialAppModel(title: "بحث", icon: "magnifyingglass", url: "https://www.google.com/search?q=\(encoded)"))
                }
            case .toggleCinema(let enabled):
                cinemaMode = enabled
            case .toggleHeadLock(let locked):
                headLockMode = locked
                recenterTrigger.toggle()
            case .closeAll:
                openWindows.removeAll()
            case .recenterWindows:
                recenterTrigger.toggle()
            }
        }
    }

    private func handleHandPinch(at point: CGPoint) {
        if point.y > 0.78 {
            let total = apps.count + 3
            let index = Int(point.x * CGFloat(total))
            if index >= 0 && index < apps.count {
                let app = apps[index]
                if openWindows.contains(where: { $0.title == app.title }) {
                    openWindows.removeAll(where: { $0.title == app.title })
                } else if openWindows.count < 3 {
                    openWindows.append(app)
                }
            } else if index == apps.count {
                cinemaMode.toggle()
            } else if index == apps.count + 1 {
                headLockMode.toggle()
                recenterTrigger.toggle()
            } else if index == apps.count + 2 {
                recenterTrigger.toggle()
            }
        }
    }
}
