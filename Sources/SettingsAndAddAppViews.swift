import SwiftUI

struct SpatialSettingsPageView: View {
    @ObservedObject var settings: SystemSettingsStore
    @ObservedObject var controllerManager: GameControllerManager
    @Binding var recenterTrigger: Bool
    @State private var selectedTab = 0

    var body: some View {
        let glyphs = controllerManager.activeGlyphs(override: settings.glyphStyle)

        VStack(spacing: 16) {
            HStack {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 38, height: 38)
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 18))
                        .foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("إعدادات نظام NOIR Vision")
                        .font(.system(size: 20, weight: .bold))
                    Text("iOS 27 Spatial Glass Engine")
                        .font(.system(size: 12))
                        .opacity(0.65)
                }
                Spacer()
            }
            .padding(.bottom, 4)

            HStack(spacing: 12) {
                Button(action: { selectedTab = 0 }) {
                    Text("النظام والبيئة والأداء")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedTab == 0 ? Color.purple : Color.white.opacity(0.12), in: Capsule())
                }
                Button(action: { selectedTab = 1 }) {
                    Text("الألعاب والتحكم و PC 🎮")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(selectedTab == 1 ? Color.purple : Color.white.opacity(0.12), in: Capsule())
                }
            }

            if selectedTab == 0 {
                VStack(spacing: 14) {
                    Button(action: { settings.isMaxPerformanceMode.toggle() }) {
                        HStack {
                            Image(systemName: "bolt.fill").font(.system(size: 20)).foregroundColor(.yellow)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("وضع القوة الكاملة (Max GPU / 120Hz)")
                                    .font(.system(size: 16, weight: .bold))
                                Text("⚠️ يرفع حرارة الجهاز ويستهلك الشحن بسرعة — يُنصح بتوصيل الشاحن")
                                    .font(.system(size: 12))
                                    .foregroundColor(.orange)
                            }
                            Spacer()
                            Text(settings.isMaxPerformanceMode ? "مفعّل ⚡" : "متوازن")
                                .font(.system(size: 14, weight: .bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(settings.isMaxPerformanceMode ? Color.orange : Color.white.opacity(0.15), in: Capsule())
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    }

                    Button(action: { settings.safetyBoundaryEnabled.toggle() }) {
                        HStack {
                            Image(systemName: "figure.walk.motion").font(.system(size: 20)).foregroundColor(.green)
                            Text("حماية المشي (فتح الكاميرا الحقيقية تلقائياً عند الحركة)")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text(settings.safetyBoundaryEnabled ? "مفعّلة ✅" : "معطّلة")
                                .font(.system(size: 14, weight: .bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(settings.safetyBoundaryEnabled ? Color.green.opacity(0.4) : Color.white.opacity(0.15), in: Capsule())
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    }

                    Button(action: {
                        settings.isWorldLocked6DoF.toggle()
                        recenterTrigger.toggle()
                    }) {
                        HStack {
                            Image(systemName: "cube.transparent.fill").font(.system(size: 20)).foregroundColor(.cyan)
                            Text("وضع النوافذ في الغرفة")
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text(settings.isWorldLocked6DoF ? "ثابت بالغرفة (6DoF)" : "يتبع نظرك")
                                .font(.system(size: 14, weight: .bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.cyan.opacity(0.35), in: Capsule())
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    }

                    HStack(spacing: 10) {
                        ForEach(VirtualEnvironment.allCases) { env in
                            Button(action: {
                                settings.environment = env
                                settings.updateAmbientAudio()
                            }) {
                                Text(env.rawValue)
                                    .font(.system(size: 13, weight: .bold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(settings.environment == env ? Color.purple : Color.white.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("رموز أزرار يد التحكم (Glyphs): \(glyphs.a) \(glyphs.b) \(glyphs.x) \(glyphs.y)")
                            .font(.system(size: 16, weight: .bold))
                        HStack(spacing: 10) {
                            ForEach(ControllerGlyphStyle.allCases, id: \.self) { style in
                                Button(action: { settings.glyphStyle = style }) {
                                    Text(style.rawValue)
                                        .font(.system(size: 14, weight: .bold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 12)
                                        .background(settings.glyphStyle == style ? Color.purple : Color.white.opacity(0.12), in: Capsule())
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))

                    Button(action: { settings.isPCInputMode.toggle() }) {
                        HStack {
                            Image(systemName: "desktopcomputer").font(.system(size: 20)).foregroundColor(.cyan)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("وضع PC (حقن الماوس والكيبورد لجميع الألعاب)")
                                    .font(.system(size: 15, weight: .bold))
                                Text("يدعم الماوس والكيبورد ويد سوني/إكسبوكس حتى لو اللعبة ما تدعمها رسمياً")
                                    .font(.system(size: 12))
                                    .opacity(0.75)
                            }
                            Spacer()
                            Text(settings.isPCInputMode ? "مفعّل ✅" : "معطّل")
                                .font(.system(size: 14, weight: .bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(settings.isPCInputMode ? Color.cyan.opacity(0.4) : Color.white.opacity(0.15), in: Capsule())
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    }
                }
            }

            Spacer()
        }
        .padding(24)
        .frame(width: 960, height: 640)
        .background(
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.11, blue: 0.16).opacity(0.95), Color(red: 0.06, green: 0.06, blue: 0.09).opacity(0.97)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(RoundedRectangle(cornerRadius: 32).stroke(Color.white.opacity(0.28), lineWidth: 2))
        .foregroundColor(.white)
    }
}

struct AppLibraryDrawerView: View {
    @ObservedObject var settings: SystemSettingsStore
    var onLaunchNow: (SpatialAppModel) -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "square.grid.2x2.fill").foregroundColor(.purple)
                Text("تطبيقات الجهاز والنظام")
                    .font(.system(size: 12, weight: .bold))
                Spacer()
                Button(action: { settings.showAppLibraryDrawer = false }) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundColor(.gray)
                }
                .airClickable(id: "close_lib_btn") { settings.showAppLibraryDrawer = false }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 54))], spacing: 10) {
                ForEach(SystemSettingsStore.builtInLibrary) { app in
                    let inDock = settings.dockApps.contains(where: { $0.title == app.title })
                    let appColor = Color(hex: app.colorHex)

                    VStack(spacing: 4) {
                        ZStack(alignment: .topTrailing) {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(LinearGradient(colors: [appColor, appColor.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 38, height: 38)
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.35), lineWidth: 1))
                                .shadow(color: appColor.opacity(0.45), radius: 5)

                            Image(systemName: app.icon)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 38, height: 38)

                            if inDock {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(.green)
                                    .background(Color.black, in: Circle())
                                    .offset(x: 3, y: -3)
                            }
                        }
                        Text(app.title)
                            .font(.system(size: 8, weight: .semibold))
                            .lineLimit(1)
                    }
                    .onTapGesture {
                        settings.toggleAppInDock(app)
                        onLaunchNow(app)
                    }
                    .airClickable(id: "lib_app_\(app.title)") {
                        settings.toggleAppInDock(app)
                        onLaunchNow(app)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 310)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.35), lineWidth: 1))
        .foregroundColor(.white)
    }
}
