import SwiftUI

struct EyeViewport: View {
    @ObservedObject var handTracker: HandTrackingManager
    @ObservedObject var voiceManager: VoiceAssistantManager
    @ObservedObject var settings: SystemSettingsStore
    @ObservedObject var controllerManager: GameControllerManager
    @ObservedObject var hwMonitor: DeviceHardwareMonitor
    @Binding var openWindows: [SpatialAppModel]
    @Binding var recenterTrigger: Bool
    @Binding var currentFPS: Int
    @State private var pendingKeyInput: String? = nil

    var body: some View {
        GeometryReader { geo in
            ZStack {
                SpatialEngineView(
                    handTracker: handTracker,
                    settings: settings,
                    controllerManager: controllerManager,
                    openWindows: $openWindows,
                    recenterTrigger: $recenterTrigger,
                    currentFPS: $currentFPS,
                    pendingKeyInput: $pendingKeyInput,
                    viewportSize: geo.size
                )

                if settings.showAppLibraryDrawer {
                    AppLibraryDrawerView(settings: settings) { app in
                        openOrToggleWindow(app)
                        settings.showAppLibraryDrawer = false
                    }
                }

                if settings.showVirtualKeyboard {
                    VStack {
                        Spacer()
                        VirtualKeyboardView(
                            settings: settings,
                            onKeyTap: { char in pendingKeyInput = char },
                            onBackspace: { pendingKeyInput = "BACKSPACE" },
                            onEnter: { pendingKeyInput = "ENTER" },
                            onClose: { settings.showVirtualKeyboard = false }
                        )
                        .padding(.bottom, 64)
                    }
                }

                if !settings.hideAllHUD {
                    VStack(spacing: 5) {
                        SystemStatusBarView(hwMonitor: hwMonitor, controllerManager: controllerManager, settings: settings)

                        HStack(spacing: 6) {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(settings.isMaxPerformanceMode ? Color.orange : Color.green)
                                    .frame(width: 6, height: 6)
                                Text("\(currentFPS)Hz")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial, in: Capsule())

                            Button(action: { voiceManager.toggleListening() }) {
                                HStack(spacing: 4) {
                                    Image(systemName: voiceManager.isWakeActive ? "waveform.circle.fill" : "mic.fill")
                                        .foregroundColor(voiceManager.isWakeActive ? .purple : .white)
                                    Text(voiceManager.assistantStatus)
                                        .font(.system(size: 9, weight: .medium))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                            }
                            .airClickable(id: "voice_mic_btn") { voiceManager.toggleListening() }

                            Button(action: { withAnimation { settings.hideAllHUD = true } }) {
                                Image(systemName: "eye.slash.fill")
                                    .font(.system(size: 9.5))
                                    .padding(6)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            .airClickable(id: "hide_hud_btn") { withAnimation { settings.hideAllHUD = true } }
                        }
                        .foregroundColor(.white)

                        if settings.isWalkingSafetyTriggered {
                            Text("👁 تم فتح الكاميرا تلقائياً لحمايتك أثناء المشي")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.green.opacity(0.85), in: Capsule())
                        }

                        Spacer()
                    }
                    .padding(.top, 10)

                    VStack {
                        Spacer()
                        HStack(spacing: 10) {
                            ForEach(settings.dockApps) { app in
                                let isOpen = openWindows.contains(where: { $0.title == app.title })
                                let appColor = Color(hex: app.colorHex)

                                VStack(spacing: 3) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .fill(LinearGradient(colors: [appColor, appColor.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(width: 34, height: 34)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                    .stroke(
                                                        LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.1)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                                        lineWidth: 1.2
                                                    )
                                            )
                                            .shadow(color: appColor.opacity(0.5), radius: 6, y: 3)

                                        Image(systemName: app.icon)
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                    Circle()
                                        .fill(isOpen ? Color.white : Color.clear)
                                        .frame(width: 4, height: 4)
                                }
                                .onTapGesture { openOrToggleWindow(app) }
                                .airClickable(id: "dock_app_\(app.title)") { openOrToggleWindow(app) }
                            }

                            Rectangle()
                                .fill(Color.white.opacity(0.3))
                                .frame(width: 1, height: 24)

                            VStack(spacing: 3) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(.ultraThinMaterial)
                                        .frame(width: 34, height: 34)
                                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.white.opacity(0.45), lineWidth: 1))
                                    Image(systemName: "square.grid.2x2.fill")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                Circle()
                                    .fill(settings.showAppLibraryDrawer ? Color.purple : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .onTapGesture { settings.showAppLibraryDrawer.toggle() }
                            .airClickable(id: "dock_library_btn") { settings.showAppLibraryDrawer.toggle() }

                            VStack(spacing: 3) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(.ultraThinMaterial)
                                        .frame(width: 34, height: 34)
                                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.white.opacity(0.45), lineWidth: 1))
                                    Image(systemName: "keyboard")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                Circle()
                                    .fill(settings.showVirtualKeyboard ? Color.purple : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .onTapGesture { settings.showVirtualKeyboard.toggle() }
                            .airClickable(id: "dock_kb_btn") { settings.showVirtualKeyboard.toggle() }

                            VStack(spacing: 3) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .fill(LinearGradient(colors: [Color.gray.opacity(0.6), Color.gray.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 34, height: 34)
                                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.white.opacity(0.55), lineWidth: 1))
                                    Image(systemName: "gearshape.fill")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.white)
                                }
                                Circle()
                                    .fill(openWindows.contains(where: { $0.isSettingsWindow }) ? Color.purple : Color.clear)
                                    .frame(width: 4, height: 4)
                            }
                            .onTapGesture { toggleSpatialSettingsWindow() }
                            .airClickable(id: "dock_settings_btn") { toggleSpatialSettingsWindow() }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(
                                    LinearGradient(colors: [.white.opacity(0.55), .purple.opacity(0.3), .white.opacity(0.15)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                    lineWidth: 1.2
                                )
                        )
                        .shadow(color: .black.opacity(0.45), radius: 15, y: 6)
                        .padding(.bottom, 12)
                    }
                } else {
                    VStack {
                        HStack {
                            Spacer()
                            Button(action: { withAnimation { settings.hideAllHUD = false } }) {
                                Image(systemName: "eye.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.6))
                                    .padding(8)
                                    .background(.ultraThinMaterial, in: Circle())
                            }
                            .airClickable(id: "show_hud_btn") { withAnimation { settings.hideAllHUD = false } }
                            .padding(.trailing, 24)
                            .padding(.top, 14)
                        }
                        Spacer()
                    }
                }

                if let point = handTracker.cursorPosition {
                    ZStack {
                        Circle()
                            .fill(handTracker.isPinching ? Color.purple : Color.white.opacity(0.95))
                            .frame(width: handTracker.isPinching ? 14 : 20, height: handTracker.isPinching ? 14 : 20)
                        Circle()
                            .stroke(Color.purple, lineWidth: 2.5)
                            .frame(width: handTracker.isPinching ? 22 : 28, height: handTracker.isPinching ? 22 : 28)
                    }
                    .position(x: point.x * geo.size.width, y: point.y * geo.size.height)
                }
            }
            .coordinateSpace(name: "EyeSpace")
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }

    private func openOrToggleWindow(_ app: SpatialAppModel) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            if let idx = openWindows.firstIndex(where: { $0.title == app.title }) {
                openWindows.remove(at: idx)
            } else {
                if openWindows.count >= 3 { openWindows.removeFirst() }
                openWindows.append(app)
            }
        }
    }

    private func toggleSpatialSettingsWindow() {
        let settingsApp = SpatialAppModel(
            title: "الإعدادات",
            icon: "gearshape.fill",
            colorHex: "#6B7280",
            url: "noir://settings",
            isSettingsWindow: true,
            width: 0.72,
            height: 0.48
        )
        openOrToggleWindow(settingsApp)
    }
}
