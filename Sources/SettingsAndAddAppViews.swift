import SwiftUI

struct NOIRSettingsView: View {
    @ObservedObject var settings: SystemSettingsStore
    @ObservedObject var controllerManager: GameControllerManager
    @Binding var recenterTrigger: Bool

    let availableIcons = ["globe", "play.rectangle.fill", "gamecontroller.fill", "tv.fill", "sparkles", "music.note", "message.fill", "cart.fill"]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "gearshape.fill").foregroundColor(.purple)
                Text("إعدادات نظام NOIR Vision")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
                Button(action: { settings.showSettingsWindow = false }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.gray)
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    // 1. وضع التتبع والمكان
                    VStack(alignment: .leading, spacing: 6) {
                        Text("التتبع المكاني (حركة الرأس والمشي)")
                            .font(.system(size: 10, weight: .bold))
                            .opacity(0.75)

                        Picker("", selection: $settings.isWorldLocked6DoF) {
                            Text("ثابت بالغرفة (6DoF)").tag(true)
                            Text("يتبع نظرك دائماً").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: settings.isWorldLocked6DoF) { _, _ in
                            recenterTrigger.toggle()
                        }
                    }

                    // 2. مظهر النظام (داكن فحمي / أبيض زجاجي)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("مظهر النظام")
                            .font(.system(size: 10, weight: .bold))
                            .opacity(0.75)

                        Picker("", selection: $settings.theme) {
                            ForEach(SystemThemeMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    // 3. الخلفيات الافتراضية والأصوات المحيطية
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("البيئة الخلفية والأصوات")
                                .font(.system(size: 10, weight: .bold))
                                .opacity(0.75)
                            Spacer()
                            Button(action: {
                                settings.isSoundMuted.toggle()
                                if settings.isSoundMuted {
                                    SoundGenerator.shared.stop()
                                } else {
                                    settings.updateAmbientAudio()
                                }
                            }) {
                                Label(settings.isSoundMuted ? "مكتوم" : "الصوت يعمل",
                                      systemImage: settings.isSoundMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(settings.isSoundMuted ? Color.red.opacity(0.25) : Color.purple.opacity(0.25), in: Capsule())
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(VirtualEnvironment.allCases) { env in
                                    Button(action: {
                                        settings.environment = env
                                        settings.updateAmbientAudio()
                                    }) {
                                        Text(env.rawValue)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(settings.environment == env ? Color.purple : Color.gray.opacity(0.25), in: Capsule())
                                            .foregroundColor(settings.environment == env ? .white : settings.theme.textColor)
                                    }
                                }
                            }
                        }
                    }

                    // 4. حالة يد التحكم (سوني / بلوتوث)
                    HStack {
                        Image(systemName: "gamecontroller.fill")
                            .foregroundColor(controllerManager.isControllerConnected ? .green : .gray)
                        Text(controllerManager.isControllerConnected ? "متصل: \(controllerManager.controllerName)" : "يد التحكم: غير متصلة (اشبك عبر البلوتوث)")
                            .font(.system(size: 10))
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(14)
        .frame(width: 280, height: 240)
        .background(settings.theme.surfaceColor.opacity(0.92))
        .foregroundColor(settings.theme.textColor)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.purple.opacity(0.5), lineWidth: 1))
    }
}

struct AddAppSheetView: View {
    @ObservedObject var settings: SystemSettingsStore
    @State private var name = ""
    @State private var url = ""
    @State private var selectedIcon = "globe"

    let icons = ["globe", "play.rectangle.fill", "gamecontroller.fill", "tv.fill", "sparkles", "music.note", "bubble.left.fill", "bolt.fill"]

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("إضافة تطبيق أو لعبة للشريط")
                    .font(.system(size: 12, weight: .bold))
                Spacer()
                Button(action: { settings.showAddAppModal = false }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                }
            }

            TextField("اسم التطبيق (مثلاً: ستريميو)", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))

            TextField("الرابط (مثلاً: web.stremio.com)", text: $url)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))

            HStack(spacing: 8) {
                ForEach(icons, id: \.self) { icon in
                    Button(action: { selectedIcon = icon }) {
                        Image(systemName: icon)
                            .font(.system(size: 12))
                            .frame(width: 26, height: 26)
                            .background(selectedIcon == icon ? Color.purple : Color.gray.opacity(0.25), in: Circle())
                            .foregroundColor(.white)
                    }
                }
            }

            Button(action: {
                guard !name.isEmpty, !url.isEmpty else { return }
                settings.addApp(title: name, icon: selectedIcon, url: url)
                settings.showAddAppModal = false
            }) {
                Text("إضافة للشريط")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Color.purple, in: Capsule())
            }
        }
        .padding(14)
        .frame(width: 260)
        .background(settings.theme.surfaceColor.opacity(0.95))
        .foregroundColor(settings.theme.textColor)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.purple.opacity(0.5), lineWidth: 1))
    }
}
