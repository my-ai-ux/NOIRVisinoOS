import SwiftUI

struct VirtualKeyboardView: View {
    @ObservedObject var settings: SystemSettingsStore
    var onKeyTap: (String) -> Void
    var onBackspace: () -> Void
    var onEnter: () -> Void
    var onClose: () -> Void

    @State private var isArabic = true

    private let enRows = [
        ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P"],
        ["A", "S", "D", "F", "G", "H", "J", "K", "L"],
        ["Z", "X", "C", "V", "B", "N", "M"]
    ]

    private let arRows = [
        ["ض", "ص", "ث", "ق", "ف", "غ", "ع", "ه", "خ", "ح"],
        ["ش", "س", "ي", "ب", "ل", "ا", "ت", "ن", "م", "ك"],
        ["ئ", "ء", "ؤ", "ر", "لا", "ى", "ة", "و", "ز", "ظ"]
    ]

    var body: some View {
        let rows = isArabic ? arRows : enRows

        VStack(spacing: 5) {
            HStack {
                Button(action: { isArabic.toggle() }) {
                    Text(isArabic ? "EN 🌐" : "عربي 🌐")
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.purple.opacity(0.35), in: Capsule())
                }
                Spacer()
                Text("لوحة مفاتيح NOIR العائمة")
                    .font(.system(size: 9, weight: .bold))
                    .opacity(0.75)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.gray)
                }
            }

            ForEach(rows, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(row, id: \.self) { key in
                        Button(action: { onKeyTap(key) }) {
                            Text(key)
                                .font(.system(size: 11, weight: .semibold))
                                .frame(width: 22, height: 24)
                                .background(Color.gray.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Button(action: onBackspace) {
                    Image(systemName: "delete.left.fill")
                        .font(.system(size: 10))
                        .frame(width: 38, height: 24)
                        .background(Color.red.opacity(0.3), in: RoundedRectangle(cornerRadius: 6))
                }

                Button(action: { onKeyTap(" ") }) {
                    Text("مسافة")
                        .font(.system(size: 9.5, weight: .bold))
                        .frame(width: 110, height: 24)
                        .background(Color.gray.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
                }

                Button(action: onEnter) {
                    Text("إدخال ↵")
                        .font(.system(size: 9.5, weight: .bold))
                        .frame(width: 48, height: 24)
                        .background(Color.purple, in: RoundedRectangle(cornerRadius: 6))
                        .foregroundColor(.white)
                }
            }
        }
        .padding(10)
        .background(settings.theme.surfaceColor.opacity(0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.purple.opacity(0.5), lineWidth: 1))
        .foregroundColor(settings.theme.textColor)
    }
}
