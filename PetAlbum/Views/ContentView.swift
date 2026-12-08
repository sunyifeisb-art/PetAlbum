import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: AlbumStore
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()

                switch store.phase {
                case .idle, .failed:
                    if store.hasContent {
                        PetGridView()
                    } else {
                        EmptyStateView(showSettings: $showSettings)
                    }
                case .requestingPermission, .listingAssets, .analyzing, .clustering:
                    ScanningView()
                case .finished:
                    if store.hasContent {
                        PetGridView()
                    } else {
                        NoPetsFoundView()
                    }
                }
            }
            .navigationTitle("宠物相册")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(store)
            }
        }
        .tint(Theme.accent)
        .task {
            store.startScanIfNeeded()
        }
    }
}

// MARK: - 空状态

struct EmptyStateView: View {
    @EnvironmentObject private var store: AlbumStore
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.12))
                    .frame(width: 140, height: 140)
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(Theme.accent)
            }

            VStack(spacing: 10) {
                Text("把宠物的成长，\n从相册里找回来")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.primaryText)

                Text("自动识别相册中的猫狗照片和视频，\n按宠物归类，按时间排成成长轨迹。")
                    .font(.system(size: 15))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(4)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    store.startScan()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                        Text("开始整理")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                Text("所有识别都在本机完成，照片不会离开这台设备")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 40)
        }
    }
}

// MARK: - 没找到宠物

struct NoPetsFoundView: View {
    @EnvironmentObject private var store: AlbumStore

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.tertiaryText)
            Text("这次没找到宠物影像")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text("可能是相册里还没有猫狗的照片，\n或者识别阈值偏严格。")
                .font(.system(size: 14))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.secondaryText)
            Spacer()
            Button {
                store.startScan()
            } label: {
                Text("重新扫描")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Theme.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 40)
        }
    }
}
