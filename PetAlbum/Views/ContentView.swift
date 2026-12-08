import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: AlbumStore
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()

                Group {
                    if !store.hasSeenOnboarding {
                        OnboardingView()
                    } else {
                        switch store.phase {
                        case .idle:
                            if store.hasContent {
                                HomeView(showSettings: $showSettings)
                            } else {
                                IdlePromptView(showSettings: $showSettings)
                            }
                        case .finished:
                            if store.hasContent {
                                HomeView(showSettings: $showSettings)
                            } else {
                                EmptyResultView(showSettings: $showSettings)
                            }
                        case .failed(let message):
                            ScanFailureView(message: message, showSettings: $showSettings)
                        default:
                            // 已经有结果时重新扫描，不要把首页整屏顶掉：
                            // 用户正在看的东西不该因为后台更新而消失
                            if store.hasContent {
                                HomeView(showSettings: $showSettings)
                            } else {
                                ScanningView()
                            }
                        }
                    }
                }
                .animation(.easeInOut(duration: 0.35), value: store.phase)
                .animation(.easeInOut(duration: 0.35), value: store.hasSeenOnboarding)
            }
            .navigationDestination(for: Pet.self) { pet in
                PetDetailView(petID: pet.id)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
            .task {
                // 相册变化监听：新拍的照片不会再被漏掉
                PhotoLibraryService.shared.startObservingChanges()
                // 引导还没看完就不要抢先弹权限；等用户真正进入主界面再续扫
                guard store.hasSeenOnboarding else { return }
                store.startScanIfNeeded()
            }
            .onChange(of: store.hasSeenOnboarding) { _, seen in
                if seen { store.startScanIfNeeded() }
            }
        }
        .tint(Theme.accent)
    }
}

// MARK: - 尚未扫描

struct IdlePromptView: View {
    @EnvironmentObject private var store: AlbumStore
    @Binding var showSettings: Bool
    @State private var appeared = false

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Spacer(minLength: 40)

                ZStack {
                    Circle()
                        .fill(Theme.accentWarm.opacity(0.28))
                        .frame(width: 168, height: 168)
                        .blur(radius: 26)
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 64, weight: .medium))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Theme.accent, Theme.accentDeep],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .scaleEffect(appeared ? 1 : 0.7)
                        .opacity(appeared ? 1 : 0)
                }

                VStack(spacing: 10) {
                    Text("找出你的宠物成长轨迹")
                        .font(.system(size: 25, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                    Text("自动扫描相册里的猫狗照片和视频，\n按个体归类，串成从小到大的时间线。")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                }

                VStack(spacing: 12) {
                    FeatureRow(icon: "sparkles", title: "本机识别", detail: "用 Apple Vision 在设备上完成，影像不出手机")
                    FeatureRow(icon: "photo.on.rectangle.angled", title: "自动归类", detail: "同一只猫或狗的照片会自动聚到一起")
                    FeatureRow(icon: "clock.arrow.circlepath", title: "成长时间线", detail: "按年份、里程碑回看它长大的样子")
                }
                .padding(.horizontal, 4)

                VStack(spacing: 12) {
                    PrimaryGlassButton(title: "开始扫描相册", systemImage: "sparkle.magnifyingglass") {
                        store.startScan()
                    }
                    Button {
                        showSettings = true
                    } label: {
                        Text("扫描前调整识别灵敏度")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .padding(.top, 4)

                Spacer(minLength: 30)
            }
            .padding(.horizontal, 22)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) { appeared = true }
        }
    }
}

private struct FeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 32, height: 32)
                .background(Theme.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassSurface(cornerRadius: 18)
    }
}

// MARK: - 扫描完成但没有结果

struct EmptyResultView: View {
    @EnvironmentObject private var store: AlbumStore
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 20) {
            EmptyGlassState(
                systemImage: "pawprint.slash",
                title: "没找到宠物影像",
                message: "相册里还没有能被识别为猫或狗的照片。\n可以试着调低识别阈值，或先拍几张宠物的照片。"
            )
            VStack(spacing: 12) {
                PrimaryGlassButton(title: "重新扫描", systemImage: "arrow.clockwise") {
                    store.clearResults()
                    store.startScan()
                }
                SecondaryGlassButton(title: "调整识别灵敏度", systemImage: "slider.horizontal.3") {
                    showSettings = true
                }
            }
        }
        .padding(.horizontal, 22)
    }
}

// MARK: - 扫描失败

struct ScanFailureView: View {
    @EnvironmentObject private var store: AlbumStore
    let message: String
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 20) {
            EmptyGlassState(
                systemImage: "exclamationmark.triangle",
                title: "扫描没能完成",
                message: message
            )
            VStack(spacing: 12) {
                PrimaryGlassButton(title: "再试一次", systemImage: "arrow.clockwise") {
                    store.startScan()
                }
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    SecondaryGlassButton(title: "打开系统设置", systemImage: "gearshape") {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
        .padding(.horizontal, 22)
    }
}