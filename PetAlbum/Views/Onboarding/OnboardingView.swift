import SwiftUI

/// 首次进入的分步引导
struct OnboardingView: View {
    @EnvironmentObject private var store: AlbumStore
    @State private var page = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            icon: "pawprint.circle.fill",
            title: "把它的成长找回来",
            detail: "相册里散落着几千张照片，\n真正属于它的可能只有几百张。\n宠物相册帮你把它们挑出来。"
        ),
        OnboardingPage(
            icon: "lock.shield.fill",
            title: "全部在手机里完成",
            detail: "识别用 Apple Vision 在本机运行，\n照片和视频不会离开这台设备，\n也不需要联网。"
        ),
        OnboardingPage(
            icon: "sparkles",
            title: "自动认出是哪一只",
            detail: "同一只猫或狗会被聚在一起，\n如果识别错了，你随时可以手动纠正。"
        )
    ]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)

            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                    VStack(spacing: 26) {
                        ZStack {
                            Circle()
                                .fill(Theme.accentWarm.opacity(0.3))
                                .frame(width: 150, height: 150)
                                .blur(radius: 24)
                            Image(systemName: item.icon)
                                .font(.system(size: 62, weight: .regular))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [Theme.accent, Theme.accentDeep],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        }

                        VStack(spacing: 12) {
                            Text(item.title)
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.primaryText)
                            Text(item.detail)
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.secondaryText)
                                .multilineTextAlignment(.center)
                                .lineSpacing(5)
                        }
                        .padding(.horizontal, 30)

                        Spacer(minLength: 0)
                    }
                    .padding(.top, 40)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            HStack(spacing: 7) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == page ? Theme.accent : Theme.accent.opacity(0.22))
                        .frame(width: index == page ? 22 : 7, height: 7)
                        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: page)
                }
            }
            .padding(.bottom, 26)

            VStack(spacing: 10) {
                PrimaryGlassButton(
                    title: page == pages.count - 1 ? "开始使用" : "继续",
                    systemImage: page == pages.count - 1 ? "checkmark" : "arrow.right"
                ) {
                    if page == pages.count - 1 {
                        store.markOnboardingSeen()
                    } else {
                        withAnimation { page += 1 }
                    }
                }
                if page < pages.count - 1 {
                    Button("跳过") {
                        store.markOnboardingSeen()
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
    }
}

private struct OnboardingPage {
    let icon: String
    let title: String
    let detail: String
}
