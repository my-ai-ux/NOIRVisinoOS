import SwiftUI

struct EyeViewport: View {
    @ObservedObject var handTracker: HandTrackingManager
    @ObservedObject var voiceManager: VoiceAssistantManager
    let apps: [SpatialAppModel]
    @Binding var activeApp: SpatialAppModel?
    @Binding var recenterTrigger: Bool
    @Binding var currentFPS: Int

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // 1. المشهد ثلاثي الأبعاد ARKit + Metal
                SpatialEngineView(
                    handTracker: handTracker,
                    activeApp: $activeApp,
                    recenterTrigger: $recenterTrigger,
                    currentFPS: $currentFPS
                )

                // 2. شريط الحالة العلوي (FPS + المساعد الصوتي)
                VStack {
                    HStack(spacing: 10) {
                        // مؤشر الأداء Hz/FPS
                        HStack(spacing: 4) {
                            Circle().fill(Color.green).frame(width: 6, height: 6)
                            Text("\(currentFPS) FPS")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial, in: Capsule())

                        // زر المساعد الصوتي NOIR Voice
                        Button(action: { voiceManager.toggleListening() }) {
                            HStack(spacing: 5) {
                                Image(systemName: voiceManager.isListening ? "waveform.circle.fill" : "mic.fill")
                                    .foregroundColor(voiceManager.isListening ? .purple : .white)
                                Text(voiceManager.assistantStatus)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                            .overlay(
                                Capsule().stroke(voiceManager.isListening ? Color.purple : Color.white.opacity(0.2), lineWidth: 1)
                            )
                        }
                    }
                    .padding(.top, 14)
                    Spacer()
                }

                // 3. شريط التطبيقات السفلي (visionOS Glass Dock)
                VStack {
                    Spacer()
                    HStack(spacing: 14) {
                        ForEach(apps) { app in
                            Button(action: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    activeApp = (activeApp?.id == app.id) ? nil : app
                                }
                            }) {
                                VStack(spacing: 3) {
                                    Image(systemName: app.icon)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 36, height: 36)
                                        .background(
                                            activeApp?.id == app.id ? Color.purple.opacity(0.8) : Color.white.opacity(0.14),
                                            in: Circle()
                                        )
                                    Text(app.title)
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.9))
                                }
                            }
                        }

                        // زر توسيط النوافذ بالفضاء
                        Button(action: { recenterTrigger.toggle() }) {
                            VStack(spacing: 3) {
                                Image(systemName: "viewfinder")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 36, height: 36)
                                    .background(Color.white.opacity(0.14), in: Circle())
                                Text("توسيط")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundColor(.white.opacity(0.9))
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.45), radius: 15)
                    .padding(.bottom, 14)
                }

                // 4. مؤشر تتبع اليد (Pinch Cursor)
                if let point = handTracker.cursorPosition {
                    Circle()
                        .fill(handTracker.isPinching ? Color.purple : Color.white.opacity(0.9))
                        .frame(width: handTracker.isPinching ? 12 : 18, height: handTracker.isPinching ? 12 : 18)
                        .overlay(Circle().stroke(Color.purple, lineWidth: 2))
                        .shadow(color: .purple.opacity(0.6), radius: 6)
                        .position(x: point.x * geo.size.width, y: point.y * geo.size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
    }
}
