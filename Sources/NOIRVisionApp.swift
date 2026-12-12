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

    @State private var activeApp: SpatialAppModel?
    @State private var isStereoMode: Bool = true
    @State private var recenterTrigger: Bool = false
    @State private var currentFPS: Int = 120

    var body: some View {
        ZStack {
            if isStereoMode {
                HStack(spacing: 2) {
                    EyeViewport(
                        handTracker: handTracker,
                        voiceManager: voiceManager,
                        apps: apps,
                        activeApp: $activeApp,
                        recenterTrigger: $recenterTrigger,
                        currentFPS: $currentFPS
                    )
                    EyeViewport(
                        handTracker: handTracker,
                        voiceManager: voiceManager,
                        apps: apps,
                        activeApp: $activeApp,
                        recenterTrigger: $recenterTrigger,
                        currentFPS: $currentFPS
                    )
                }
                .background(Color.black)
                .ignoresSafeArea()
            } else {
                EyeViewport(
                    handTracker: handTracker,
                    voiceManager: voiceManager,
                    apps: apps,
                    activeApp: $activeApp,
                    recenterTrigger: $recenterTrigger,
                    currentFPS: $currentFPS
                )
                .ignoresSafeArea()
            }

            // زر تبديل وضع النظارة (مقسوم) / الشاشة الكاملة
            VStack {
                HStack {
                    Spacer()
                    Button(action: { isStereoMode.toggle() }) {
                        Image(systemName: isStereoMode ? "eyeglasses" : "iphone")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .padding(9)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .padding(.trailing, 16)
                    .padding(.top, 12)
                }
                Spacer()
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            setupVoiceCommands()
            // تشغيل الاستماع المستمر تلقائياً (ينتظر كلمة: NOIR شغل)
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
                if let found = apps.first(where: { $0.title.lowercased() == name.lowercased() }) {
                    activeApp = found
                }
            case .searchWeb(let query):
                if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
                    activeApp = SpatialAppModel(
                        title: "بحث",
                        icon: "magnifyingglass",
                        url: "https://www.google.com/search?q=\(encoded)"
                    )
                }
            case .closeAll:
                activeApp = nil
            case .recenterWindows:
                recenterTrigger.toggle()
            }
        }
    }

    private func handleHandPinch(at normalizedPoint: CGPoint) {
        // إذا ضم المستخدم أصابعه في منطقة الشريط السفلي يفتح أو يبدل التطبيقات
        if normalizedPoint.y > 0.78 {
            let totalButtons = apps.count + 1 // +1 لزر التوسيط
            let index = Int(normalizedPoint.x * CGFloat(totalButtons))
            if index >= 0 && index < apps.count {
                activeApp = (activeApp?.id == apps[index].id) ? nil : apps[index]
            } else if index == apps.count {
                recenterTrigger.toggle()
            }
        }
    }
}
