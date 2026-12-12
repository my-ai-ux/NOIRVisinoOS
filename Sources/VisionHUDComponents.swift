import SwiftUI

struct EyeViewport: View {
    @ObservedObject var handTracker: HandTrackingManager
    @ObservedObject var voiceManager: VoiceAssistantManager
    let apps: [SpatialAppModel]
    @Binding var openWindows: [SpatialAppModel]
    @Binding var recenterTrigger: Bool
    @Binding var cinemaMode: Bool
    @Binding var headLockMode: Bool
    @Binding var currentFPS: Int

    private var thermalLabel: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "بارد"
        case .fair: return "دافئ"
        case .serious, .critical: return "حار"
        @unknown default: return "طبيعي"
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                SpatialEngineView(
                    handTracker: handTracker,
                    openWindows: $openWindows,
                    recenterTrigger: $recenterTrigger,
                    cinemaMode: $cinemaMode,
                    headLockMode: $headLockMode,
                    currentFPS: $currentFPS
                )

                // الشريط العلوي (FPS + الحرارة + المساعد الصوتي)
                VStack {
                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Circle().fill(Color.green).frame(width: 6, height: 6)
                            Text("\(currentFPS)Hz • \(thermalLabel)")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())

                        Button(action: { voiceManager.toggleListening() }) {
                            HStack(spacing: 5) {
                                Image(systemName: voiceManager.isWakeActive ? "waveform.circle.fill" : "mic.fill")
                                    .foregroundColor(voiceManager.isWakeActive ? .purple : .white)
                                Text(voiceManager.assistantStatus)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    .padding(.top, 12)
                    Spacer()
                }

                // شريط تطبيقات visionOS السفلي
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        ForEach(apps) { app in
                            let isOpen = openWindows.contains(where: { $0.title == app.title })
                            Button(action: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    if isOpen {
                                        openWindows.removeAll(where: { $0.title == app.title })
                                    } else if openWindows.count < 3 {
                                        openWindows.append(app)
                                    }
                                }
                            }) {
                                VStack(spacing: 3) {
                                    Image(systemName: app.icon)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 32, height: 32)
                                        .background(isOpen ? Color.purple.opacity(0.85) : Color.white.opacity(0.15), in: Circle())
                                    Text(app.title)
                                        .font(.system(size: 7.5, weight: .semibold))
                                        .foregroundColor(.white)
                                }
                            }
                        }

                        // زر وضع السينما
                        Button(action: { cinemaMode.toggle() }) {
                            VStack(spacing: 3) {
                                Image(systemName: cinemaMode ? "film.fill" : "film")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(cinemaMode ? Color.purple : Color.white.opacity(0.15), in: Circle())
                                Text("سينما")
                                    .font(.system(size: 7.5, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }

                        // زر قفل التتبع (تتبع الرأس / تثبيت بالغرفة)
                        Button(action: {
                            headLockMode.toggle()
                            recenterTrigger.toggle()
                        }) {
                            VStack(spacing: 3) {
                                Image(systemName: headLockMode ? "lock.fill" : "lock.open.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(headLockMode ? Color.purple : Color.white.opacity(0.15), in: Circle())
                                Text(headLockMode ? "يتبعك" : "ثابت")
                                    .font(.system(size: 7.5, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }

                        // زر التوسيط
                        Button(action: { recenterTrigger.toggle() }) {
                            VStack(spacing: 3) {
                                Image(systemName: "viewfinder")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 32, height: 32)
                                    .background(Color.white.opacity(0.15), in: Circle())
                                Text("توسيط")
                                    .font(.system(size: 7.5, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                    .padding(.bottom, 12)
                }

                // مؤشر اليد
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
