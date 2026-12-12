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
                    openWindows: $openWindows,
                    recenterTrigger: $recenterTrigger,
                    currentFPS: $currentFPS,
                    pendingKeyInput: $pendingKeyInput
                )

                if settings.showSettingsWindow {
                    NOIRSettingsView(settings: settings, controllerManager: controllerManager, recenterTrigger: $recenterTrigger)
                }
                if settings.showAddAppModal {
                    AddAppSheetView(settings: settings)
                }

                // لوحة المفاتيح العائمة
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
                        .padding(.bottom, 58)
                    }
                }

                if !settings.hideAllHUD {
                    VStack(spacing: 5) {
                        SystemStatusBarView(hwMonitor: hwMonitor, controllerManager: controllerManager, settings: settings)

                        HStack(spacing: 6) {
                            HStack(spacing: 4) {
                                Circle().fill(settings.isMaxPerformanceMode ? Color.orange : Color.green).frame(width: 6, height: 6)
                                Text("\(currentFPS)Hz")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(settings.theme.surfaceColor.opacity(0.85), in: Capsule())

                            Button(action: { voiceManager.toggleListening() }) {
                                HStack(spacing: 4) {
                                    Image(systemName: voiceManager.isWakeActive ? "waveform.circle.fill" : "mic.fill")
                                        .foregroundColor(voiceManager.isWakeActive ? .purple : settings.theme.textColor)
                                    Text(voiceManager.assistantStatus)
                                        .font(.system(size: 9, weight: .medium))
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(settings.theme.surfaceColor.opacity(0.85), in: Capsule())
                            }

                            Button(action: { withAnimation { settings.hideAllHUD = true } }) {
                                Image(systemName: "eye.slash.fill")
                                    .font(.system(size: 9.5))
                                    .padding(6)
                                    .background(settings.theme.surfaceColor.opacity(0.85), in: Circle())
                            }
                        }
                        .foregroundColor(settings.theme.textColor)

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

                    // مقبض التكبير والتصغير
                    if !openWindows.isEmpty {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(8)
                                    .background(Color.purple.opacity(0.85), in: Circle())
                                    .gesture(
                                        DragGesture()
                                            .onChanged { value in
                                                let delta = (value.translation.width - value.translation.height) * 0.0015
                                                for i in openWindows.indices {
                                                    openWindows[i].width = min(1.2, max(0.35, openWindows[i].width + delta))
                                                    openWindows[i].height = openWindows[i].width * 0.62
                                                }
                                            }
                                    )
                                    .padding(.trailing, 32)
                                    .padding(.bottom, 68)
                            }
                        }
                    }

                    // الشريط السفلي المخصص
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            ForEach(settings.customApps) { app in
                                let isOpen = openWindows.contains(where: { $0.id == app.id })
                                Button(action: {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                        if isOpen {
                                            openWindows.removeAll(where: { $0.id == app.id })
                                        } else if openWindows.count < 3 {
                                            openWindows.append(app)
                                        }
                                    }
                                }) {
                                    VStack(spacing: 2) {
                                        Image(systemName: app.icon)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundColor(isOpen ? .white : settings.theme.textColor)
                                            .frame(width: 28, height: 28)
                                            .background(isOpen ? Color.purple : Color.gray.opacity(0.22), in: Circle())
                                        Text(app.title)
                                            .font(.system(size: 6.8, weight: .semibold))
                                            .foregroundColor(settings.theme.textColor)
                                            .lineLimit(1)
                                    }
                                }
                                .contextMenu {
                                    Button(role: .destructive) {
                                        settings.removeApp(app)
                                        openWindows.removeAll(where: { $0.id == app.id })
                                    } label: {
                                        Label("حذف من الشريط", systemImage: "trash")
                                    }
                                }
                            }

                            // زر لوحة المفاتيح العائمة
                            Button(action: { settings.showVirtualKeyboard.toggle() }) {
                                VStack(spacing: 2) {
                                    Image(systemName: "keyboard")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(settings.showVirtualKeyboard ? .white : settings.theme.textColor)
                                        .frame(width: 28, height: 28)
                                        .background(settings.showVirtualKeyboard ? Color.purple : Color.gray.opacity(0.22), in: Circle())
                                    Text("كيبورد")
                                        .font(.system(size: 6.8, weight: .semibold))
                                        .foregroundColor(settings.theme.textColor)
                                }
                            }

                            // زر + لإضافة تطبيق
                            Button(action: { settings.showAddAppModal.toggle() }) {
                                VStack(spacing: 2) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundColor(.white)
                                        .frame(width: 28, height: 28)
                                        .background(Color.purple.opacity(0.75), in: Circle())
                                    Text("إضافة")
                                        .font(.system(size: 6.8, weight: .semibold))
                                        .foregroundColor(settings.theme.textColor)
                                }
                            }

                            // زر الإعدادات
                            Button(action: { settings.showSettingsWindow.toggle() }) {
                                VStack(spacing: 2) {
                                    Image(systemName: "gearshape.fill")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundColor(settings.theme.textColor)
                                        .frame(width: 28, height: 28)
                                        .background(Color.gray.opacity(0.22), in: Circle())
                                    Text("الإعدادات")
                                        .font(.system(size: 6.8, weight: .semibold))
                                        .foregroundColor(settings.theme.textColor)
                                }
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(settings.theme.surfaceColor.opacity(0.88), in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                        .padding(.bottom, 12)
                    }
                } else {
                    VStack {
                        HStack {
                            Spacer()
                            Button(action: { withAnimation { settings.hideAllHUD = false } }) {
                                Image(systemName: "eye.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.5))
                                    .padding(8)
                                    .background(Color.black.opacity(0.3), in: Circle())
                            }
                            .padding(.trailing, 24)
                            .padding(.top, 14)
                        }
                        Spacer()
                    }
                }

                // مؤشر تتبع اليد
                if let point = handTracker.cursorPosition {
                    Circle()
                        .fill(handTracker.isPinching ? Color.purple : Color.white.opacity(0.9))
                        .frame(width: handTracker.isPinching ? 12 : 18, height: handTracker.isPinching ? 12 : 18)
                        .overlay(Circle().stroke(Color.purple, lineWidth: 2))
                        .position(x: point.x * geo.size.width, y: point.y * geo.size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}
