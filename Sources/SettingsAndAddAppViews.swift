import SwiftUI

struct NOIRSettingsView: View {
    @ObservedObject var settings: SystemSettingsStore
    @ObservedObject var controllerManager: GameControllerManager
    @Binding var recenterTrigger: Bool
    @State private var selectedTab = 0 // 0 = النظام، 1 = الألعاب والتحكم

    var body: some View {
        let glyphs = controllerManager.activeGlyphs(override: settings.glyphStyle)

        VStack(spacing: 10) {
            // رأس النافذة
            HStack {
                Image(systemName: "gearshape.fill").foregroundColor(.purple)
                Text("إعدادات NOIR Vision")
                    .font(.system(size: 12, weight: .bold))
                Spacer()
                Button(action: { settings.showSettingsWindow = false }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                }
            }

            // تبويبات الإعدادات
            Picker("", selection: $selectedTab) {
                Text("النظام والبيئة").tag(0)
                Text("الألعاب والتحكم 🎮").tag(1)
            }
            .pickerStyle(.segmented)

            ScrollView {
                if selectedTab == 0 {
                    // --- تبويب 1: النظام والبيئة والقوة الكاملة ---
                    VStack(alignment: .leading, spacing: 10) {
                        // وضع القوة الكاملة (Overdrive)
                        VStack(alignment: .leading, spacing: 4) {
                            Toggle(isOn: $settings.isMaxPerformanceMode) {
                                HStack(spacing: 5) {
                                    Image(systemName: "bolt.fill").foregroundColor(.yellow)
                                    Text("وضع القوة الكاملة (Max GPU/120Hz)")
                                        .font(.system(size: 10.5, weight: .bold))
                                }
                            }
                            .tint(.purple)

                            Text("⚠️ ملاحظة: تفعيل القوة الكاملة يرفع حرارة الجهاز ويستهلك الشحن بشكل أسرع، يُنصح بتوصيل الجوال بالشاحن.")
                                .font(.system(size: 8.5))
                                .foregroundColor(.orange)
                        }
                        .padding(8)
                        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))

                        // التتبع المكاني
                        VStack(alignment: .leading, spacing: 4) {
                            Text("حركة النوافذ في الغرفة")
                                .font(.system(size: 9.5, weight: .bold)).opacity(0.75)
                            Picker("", selection: $settings.isWorldLocked6DoF) {
                                Text("ثابت بالغرفة (6DoF)").tag(true)
                                Text("يتبع نظرك").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: settings.isWorldLocked6DoF) { _, _ in recenterTrigger.toggle() }
                        }

                        // مظهر النظام
                        VStack(alignment: .leading, spacing: 4) {
                            Text("مظهر النظام")
                                .font(.system(size: 9.5, weight: .bold)).opacity(0.75)
                            Picker("", selection: $settings.theme) {
                                ForEach(SystemThemeMode.allCases, id: \.self) { mode in
                                    Text(mode.rawValue).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        // البيئات والأصوات
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("الخلفيات والأصوات")
                                    .font(.system(size: 9.5, weight: .bold)).opacity(0.75)
                                Spacer()
                                Button(action: {
                                    settings.isSoundMuted.toggle()
                                    if settings.isSoundMuted { SoundGenerator.shared.stop() }
                                    else { settings.updateAmbientAudio() }
                                }) {
                                    Text(settings.isSoundMuted ? "🔇 مكتوم" : "🔊 الصوت يعمل")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.purple.opacity(0.25), in: Capsule())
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
                                                .font(.system(size: 9, weight: .semibold))
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 5)
                                                .background(settings.environment == env ? Color.purple : Color.gray.opacity(0.25), in: Capsule())
                                                .foregroundColor(settings.environment == env ? .white : settings.theme.textColor)
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else {
                    // --- تبويب 2: الألعاب والتحكم (أزرار سوني/إكسبوكس + وضع PC) ---
                    VStack(alignment: .leading, spacing: 10) {
                        // اختيار شكل أزرار اليد
                        VStack(alignment: .leading, spacing: 5) {
                            Text("شكل أزرار يد التحكم (Glyphs)")
                                .font(.system(size: 10, weight: .bold))
                            Picker("", selection: $settings.glyphStyle) {
                                ForEach(ControllerGlyphStyle.allCases, id: \.self) { style in
                                    Text(style.rawValue).tag(style)
                                }
                            }
                            .pickerStyle(.segmented)

                            // معاينة الأزرار الحالية
                            HStack(spacing: 12) {
                                Spacer()
                                Text("تأكيد: \(glyphs.a)").font(.system(size: 10, weight: .bold)).foregroundColor(.green)
                                Text("رجوع: \(glyphs.b)").font(.system(size: 10, weight: .bold)).foregroundColor(.red)
                                Text("إجراء: \(glyphs.x)").font(.system(size: 10, weight: .bold)).foregroundColor(.blue)
                                Text("قائمة: \(glyphs.y)").font(.system(size: 10, weight: .bold)).foregroundColor(.yellow)
                                Spacer()
                            }
                            .padding(.vertical, 5)
                            .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                        }

                        // وضع PC: دعم الماوس والكيبورد لأي لعبة أو تطبيق
                        VStack(alignment: .leading, spacing: 4) {
                            Toggle(isOn: $settings.isPCInputMode) {
                                HStack(spacing: 5) {
                                    Image(systemName: "desktopcomputer").foregroundColor(.cyan)
                                    Text("وضع PC (حقن الماوس والكيبورد)")
                                        .font(.system(size: 10, weight: .bold))
                                }
                            }
                            .tint(.cyan)

                            Text("يجبر جميع الألعاب والتطبيقات على العمل كنسخة كمبيوتر ودعم الماوس والكيبورد (WASD + نقر) حتى لو لم تدعمها رسمياً.")
                                .font(.system(size: 8.5))
                                .opacity(0.75)
                        }
                        .padding(8)
                        .background(Color.cyan.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))

                        // حالة الأجهزة المتصلة
                        VStack(alignment: .leading, spacing: 4) {
                            Text("الأجهزة المتصلة حالياً:")
                                .font(.system(size: 9.5, weight: .bold))
                            Text("• اليد: \(controllerManager.isControllerConnected ? "\(controllerManager.controllerName) (\(controllerManager.controllerBatteryLevel ?? 100)%)" : "غير متصلة")")
                                .font(.system(size: 9))
                            Text("• الماوس: \(controllerManager.isMouseConnected ? "متصل ✅" : "غير متصل") | الكيبورد: \(controllerManager.isKeyboardConnected ? "متصل ✅" : "غير متصل")")
                                .font(.system(size: 9))
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 300, height: 265)
        .background(settings.theme.surfaceColor.opacity(0.94))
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

            TextField("اسم التطبيق (مثلاً: GeForce NOW)", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))

            TextField("الرابط (مثلاً: play.geforcenow.com)", text: $url)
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
        .frame(width: 265)
        .background(settings.theme.surfaceColor.opacity(0.95))
        .foregroundColor(settings.theme.textColor)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.purple.opacity(0.5), lineWidth: 1))
    }
}
