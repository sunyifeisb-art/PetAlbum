import SwiftUI

// MARK: - 液态玻璃容器

/// 统一封装：iOS 26 走原生 Liquid Glass，老系统退回毛玻璃 + 描边
struct GlassSurface: ViewModifier {
    var cornerRadius: CGFloat = Theme.cardRadius
    var tint: Color?
    var interactive: Bool = false
    var strokeOpacity: Double = 0.45
    /// 是否叠一层顶部高光，让玻璃有真实的厚度感
    var highlight: Bool = true

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(glass, in: shape)
                .overlay {
                    if highlight {
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(colorScheme == .dark ? 0.30 : 0.65),
                                        Color.white.opacity(0.02)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.8
                            )
                            .allowsHitTesting(false)
                    }
                }
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Theme.glassStroke, lineWidth: 0.9))
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.07),
                    radius: 20, x: 0, y: 10
                )
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        var base: Glass = .regular
        if let tint { base = base.tint(tint) }
        if interactive { base = base.interactive() }
        return base
    }
}

extension View {
    /// 玻璃卡片
    func glassSurface(
        cornerRadius: CGFloat = Theme.cardRadius,
        tint: Color? = nil,
        interactive: Bool = false,
        strokeOpacity: Double = 0.45,
        highlight: Bool = true
    ) -> some View {
        modifier(
            GlassSurface(
                cornerRadius: cornerRadius,
                tint: tint,
                interactive: interactive,
                strokeOpacity: strokeOpacity,
                highlight: highlight
            )
        )
    }

    /// 玻璃胶囊标签
    func glassCapsule(tint: Color? = nil) -> some View {
        modifier(GlassSurface(cornerRadius: 999, tint: tint, strokeOpacity: 0.5))
    }
}

// MARK: - 卡片

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = Theme.cardRadius
    var padding: CGFloat = 16
    var tint: Color?
    var interactive: Bool = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .glassSurface(cornerRadius: cornerRadius, tint: tint, interactive: interactive)
    }
}

// MARK: - 胶囊标签

struct GlassPill: View {
    let text: String
    var systemImage: String?
    var tint: Color = Theme.primaryText

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .glassCapsule()
    }
}

// MARK: - 主按钮

struct PrimaryGlassButton: View {
    let title: String
    var systemImage: String?
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                LinearGradient(
                    colors: [Theme.accent, Theme.accentDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
            )
            .shadow(color: Theme.accent.opacity(0.35), radius: 16, y: 8)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// 次级玻璃按钮
struct SecondaryGlassButton: View {
    let title: String
    var systemImage: String?
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Theme.accentDeep)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .glassSurface(cornerRadius: 18, interactive: true)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

/// 按下时轻微缩放
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - 分区标题

struct GlassSectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
            }
            Spacer()
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - 空状态

struct EmptyGlassState: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.accent.opacity(0.7))
            Text(title)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 24)
        .glassSurface(cornerRadius: 28)
    }
}
