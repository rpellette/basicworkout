import SwiftUI
import UIKit

enum AppColors {
    static let accent = Color("AccentColor")

    static let work = Color("AccentColor")
    static let rest = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.25, green: 0.72, blue: 0.52, alpha: 1)
            : UIColor(red: 0.14, green: 0.58, blue: 0.39, alpha: 1)
    })
    static let ready = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.96, green: 0.72, blue: 0.22, alpha: 1)
            : UIColor(red: 0.85, green: 0.55, blue: 0.05, alpha: 1)
    })

    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let surfaceFill = Color(uiColor: .secondarySystemFill)
    static let subtleFill = Color(uiColor: .tertiarySystemFill)
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            r = 0.3; g = 0.43; b = 0.96
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}
