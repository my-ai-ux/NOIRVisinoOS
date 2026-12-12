import SwiftUI
import UIKit

/// محول النقر الهوائي: يحوّل حركة ضم الأصابع (Air Pinch) إلى نقرة حقيقية على أي زر في الواجهة أو القائمة السفلية
class AirTouchRouter {
    static let shared = AirTouchRouter()
    private var registeredActions: [(id: String, frame: CGRect, action: () -> Void)] = []

    func registerButton(id: String, frame: CGRect, action: @escaping () -> Void) {
        registeredActions.removeAll { $0.id == id }
        registeredActions.append((id: id, frame: frame, action: action))
    }

    func unregisterButton(id: String) {
        registeredActions.removeAll { $0.id == id }
    }

    /// يستدعى فور ضم الأصابع بالهواء؛ يبحث عن أي زر تحت المؤشر ويضغطه فوراً
    func triggerAirClick(at normalizedPoint: CGPoint, in containerSize: CGSize) -> Bool {
        let screenPt = CGPoint(x: normalizedPoint.x * containerSize.width,
                               y: normalizedPoint.y * containerSize.height)

        // البحث من الأحدث للأقدم (لأولوية النوافذ العلوية)
        for item in registeredActions.reversed() {
            // توسيع منطقة الالتقاط قليلاً (+10pt) لتسهيل الضغط باليد في الهواء
            let expandedFrame = item.frame.insetBy(dx: -10, dy: -10)
            if expandedFrame.contains(screenPt) {
                DispatchQueue.main.async {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    item.action()
                }
                return true
            }
        }
        return false
    }
}

/// أداة ربط أي زر SwiftUI بالضغط الهوائي (Air Pinch) تلقائياً
struct AirClickableModifier: ViewModifier {
    let id: String
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    Color.clear
                        .onAppear {
                            let frame = geo.frame(in: .named("EyeSpace"))
                            AirTouchRouter.shared.registerButton(id: id, frame: frame, action: action)
                        }
                        .onChange(of: geo.frame(in: .named("EyeSpace"))) { _, newFrame in
                            AirTouchRouter.shared.registerButton(id: id, frame: newFrame, action: action)
                        }
                        .onDisappear {
                            AirTouchRouter.shared.unregisterButton(id: id)
                        }
                }
            )
    }
}

extension View {
    func airClickable(id: String, action: @escaping () -> Void) -> some View {
        self.modifier(AirClickableModifier(id: id, action: action))
    }
}
