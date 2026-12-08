import SwiftUI
import UIKit

/// 全局设计令牌
/// 所有颜色均为动态色：随系统浅色 / 深色自动切换，液态玻璃在深色下的通透感才成立。
enum Theme {

    // MARK: - 动态色工具

    /// 用 UIKit 的动态色构造 SwiftUI Color，随 trait 变化
    private static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? dark : light
        })
    }

    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> UIColor {
        UIColor(red: r, green: g, blue: b, alpha: 1)
    }

    // MARK: - 背景

    static let backgroundTop = dynamic(
        light: rgb(0.996, 0.976, 0.957),
        dark: rgb(0.086, 0.078, 0.075)
    )
    static let backgroundMid = dynamic(
        light: rgb(0.984, 0.949, 0.925),
        dark: rgb(0.110, 0.098, 0.094)
    )
    static let backgroundBottom = dynamic(
        light: rgb(0.964, 0.925, 0.898),
        dark: rgb(0.055, 0.050, 0.048)
    )
    static let background = dynamic(
        light: rgb(0.988, 0.965, 0.945),
        dark: rgb(0.078, 0.070, 0.067)
    )

    // MARK: - 品牌色

    static let accent = dynamic(
        light: rgb(0.909, 0.435, 0.267),
        dark: rgb(0.976, 0.549, 0.353)
    )
    static let accentWarm = dynamic(
        light: rgb(0.960, 0.686, 0.372),
        dark: rgb(0.988, 0.749, 0.435)
    )
    static let accentSoft = dynamic(
        light: rgb(0.988, 0.878, 0.827),
        dark: rgb(0.318, 0.180, 0.125)
    )
    static let accentDeep = dynamic(
        light: rgb(0.741, 0.290, 0.157),
        dark: rgb(0.898, 0.427, 0.259)
    )

    // MARK: - 文字

    static let primaryText = dynamic(
        light: rgb(0.157, 0.137, 0.125),
        dark: rgb(0.973, 0.965, 0.957)
    )
    static let secondaryText = dynamic(
        light: rgb(0.420, 0.365, 0.325),
        dark: rgb(0.741, 0.718, 0.702)
    )
    static let tertiaryText = dynamic(
        light: rgb(0.612, 0.561, 0.514),
        dark: rgb(0.541, 0.522, 0.510)
    )

    // MARK: - 其他

    static let card = dynamic(
        light: .white,
        dark: rgb(0.137, 0.125, 0.122)
    )
    static let separator = dynamic(
        light: rgb(0.910, 0.871, 0.835),
        dark: rgb(0.235, 0.220, 0.216)
    )
    /// 玻璃描边：浅色下用白，深色下用低亮白，避免边缘发灰
    static let glassStroke = dynamic(
        light: UIColor.white.withAlphaComponent(0.55),
        dark: UIColor.white.withAlphaComponent(0.18)
    )
    static let cardRadius: CGFloat = 24

    // MARK: - 物种配色

    static func tint(for species: AnimalSpecies) -> Color {
        switch species {
        case .cat:
            return dynamic(light: rgb(0.933, 0.545, 0.325), dark: rgb(0.976, 0.620, 0.400))
        case .dog:
            return dynamic(light: rgb(0.541, 0.612, 0.878), dark: rgb(0.639, 0.706, 0.949))
        case .other:
            return dynamic(light: rgb(0.404, 0.706, 0.588), dark: rgb(0.478, 0.792, 0.671))
        }
    }

    static func gradient(for species: AnimalSpecies) -> LinearGradient {
        let base = tint(for: species)
        return LinearGradient(
            colors: [base.opacity(0.85), base.opacity(0.55)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - 背景

/// 柔和的光晕背景，玻璃卡片浮在上面
struct AuroraBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.backgroundTop, Theme.backgroundMid, Theme.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )

            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height

                Circle()
                    .fill(Theme.accentWarm.opacity(isDark ? 0.20 : 0.28))
                    .frame(width: w * 1.1)
                    .blur(radius: 90)
                    .offset(x: -w * 0.32, y: -h * 0.22)

                Circle()
                    .fill(Theme.accent.opacity(isDark ? 0.22 : 0.16))
                    .frame(width: w * 0.95)
                    .blur(radius: 110)
                    .offset(x: w * 0.42, y: h * 0.12)

                Circle()
                    .fill(
                        (isDark
                            ? Color(red: 0.32, green: 0.42, blue: 0.78)
                            : Color(red: 0.65, green: 0.76, blue: 0.95))
                            .opacity(isDark ? 0.26 : 0.18)
                    )
                    .frame(width: w * 0.8)
                    .blur(radius: 120)
                    .offset(x: -w * 0.20, y: h * 0.62)
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
    }
}

// MARK: - 触感

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
