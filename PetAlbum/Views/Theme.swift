import SwiftUI
import UIKit

/// 全局设计令牌
enum Theme {

    // MARK: - 背景

    static let backgroundTop = Color(red: 0.996, green: 0.976, blue: 0.957)
    static let backgroundMid = Color(red: 0.984, green: 0.949, blue: 0.925)
    static let backgroundBottom = Color(red: 0.964, green: 0.925, blue: 0.898)
    static let background = Color(red: 0.988, green: 0.965, blue: 0.945)

    // MARK: - 品牌色

    static let accent = Color(red: 0.909, green: 0.435, blue: 0.267)
    static let accentWarm = Color(red: 0.960, green: 0.686, blue: 0.372)
    static let accentSoft = Color(red: 0.988, green: 0.878, blue: 0.827)
    static let accentDeep = Color(red: 0.741, green: 0.290, blue: 0.157)

    // MARK: - 文字

    static let primaryText = Color(red: 0.157, green: 0.137, blue: 0.125)
    static let secondaryText = Color(red: 0.420, green: 0.365, blue: 0.325)
    static let tertiaryText = Color(red: 0.612, green: 0.561, blue: 0.514)

    // MARK: - 其他

    static let card = Color.white
    static let separator = Color(red: 0.910, green: 0.871, blue: 0.835)
    static let cardRadius: CGFloat = 24

    // MARK: - 物种配色

    static func tint(for species: AnimalSpecies) -> Color {
        switch species {
        case .cat: return Color(red: 0.933, green: 0.545, blue: 0.325)
        case .dog: return Color(red: 0.541, green: 0.612, blue: 0.878)
        case .other: return Color(red: 0.404, green: 0.706, blue: 0.588)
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
                    .fill(Theme.accentWarm.opacity(0.28))
                    .frame(width: w * 1.1)
                    .blur(radius: 90)
                    .offset(x: -w * 0.32, y: -h * 0.22)

                Circle()
                    .fill(Theme.accent.opacity(0.16))
                    .frame(width: w * 0.95)
                    .blur(radius: 110)
                    .offset(x: w * 0.42, y: h * 0.12)

                Circle()
                    .fill(Color(red: 0.65, green: 0.76, blue: 0.95).opacity(0.18))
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