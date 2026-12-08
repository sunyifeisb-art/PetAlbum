import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var store: AlbumStore
    @Environment(\.dismiss) private var dismiss

    @State private var showClearConfirm = false
    @State private var showRenameAll = false
    @State private var draftName = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    SectionCard(title: "识别灵敏度", subtitle: "越小越严格，越大越容易把不同个体归到一起") {
                        VStack(spacing: 10) {
                            HStack {
                                Text("严格")
                                Spacer()
                                Text(String(format: "%.2f", store.distanceThreshold))
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.accentDeep)
                                Spacer()
                                Text("宽松")
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.tertiaryText)

                            Slider(
                                value: Binding(
                                    get: { Double(store.distanceThreshold) },
                                    set: { store.distanceThreshold = Float($0) }
                                ),
                                in: 0.5...1.2,
                                step: 0.01
                            )
                            .tint(Theme.accent)
                        }
                    }

                    SectionCard(title: "时间连贯性", subtitle: "同一只宠物两次出现间隔超过这个天数，会被拆成两只") {
                        VStack(spacing: 10) {
                            HStack {
                                Text("1 个月")
                                Spacer()
                                Text(gapText(store.maxDayGap))
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(Theme.accentDeep)
                                Spacer()
                                Text("3 年")
                            }
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.tertiaryText)

                            Slider(
                                value: Binding(
                                    get: { Double(store.maxDayGap) },
                                    set: { store.maxDayGap = Int($0) }
                                ),
                                in: 30...1100,
                                step: 10
                            )
                            .tint(Theme.accent)
                        }
                    }

                    if PhotoLibraryService.shared.isLimited() {
                        SectionCard(
                            title: "只授权了部分照片",
                            subtitle: "当前只能访问你选中的那些照片，新拍的不会自动出现在这里"
                        ) {
                            SecondaryGlassButton(title: "追加更多照片", systemImage: "photo.badge.plus") {
                                PhotoLibraryService.shared.presentLimitedPicker(from: keyWindowRoot())
                            }
                        }
                    }

                    VStack(spacing: 10) {
                        SecondaryGlassButton(title: "重新扫描相册", systemImage: "arrow.clockwise") {
                            // 不清空：apply() 会按影像交集把名字/生日/备注/收藏原样继承回来
                            store.startScan()
                            dismiss()
                        }
                        SecondaryGlassButton(title: "清空识别结果", systemImage: "trash") {
                            showClearConfirm = true
                        }
                    }

                    SectionCard(title: "关于", subtitle: nil) {
                        VStack(alignment: .leading, spacing: 10) {
                            InfoLine(label: "版本", value: appVersion)
                            Divider().opacity(0.4)
                            InfoLine(label: "识别引擎", value: "Apple Vision（本机）")
                            Divider().opacity(0.4)
                            InfoLine(label: "上次扫描", value: lastScanText)
                            Divider().opacity(0.4)
                            InfoLine(label: "已归类", value: "\(store.pets.count) 只 · \(store.totalMediaCount) 条影像")
                            if store.skippedCloudCount > 0 {
                                Divider().opacity(0.4)
                                InfoLine(
                                    label: "未在本机",
                                    value: "\(store.skippedCloudCount) 条（iCloud 上，未下载）"
                                )
                            }
                        }
                    }

                    Text("所有识别都在本机完成，照片和视频不会上传到任何服务器。")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .alert("清空识别结果？", isPresented: $showClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("清空", role: .destructive) {
                    store.clearResults()
                    dismiss()
                }
            } message: {
                Text("会删除本机保存的识别结果，不会动相册里的原始照片。")
            }
        }
        .presentationDetents([.large])
    }

    /// 拿最前面的视图控制器，交给系统相册选择器用
    private func keyWindowRoot() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var controller = scene?.keyWindow?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    /// 把天数换成「N 天 / N 个月 / N 年」的自然说法
    private func gapText(_ days: Int) -> String {
        if days < 60 { return "\(days) 天" }
        if days < 720 { return "\(days / 30) 个月" }
        return String(format: "%.1f 年", Double(days) / 365)
    }

    private var lastScanText: String {
        guard let date = store.lastScanDate else { return "还没扫描过" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f.string(from: date)
    }
}

private struct SectionCard<Content: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 22)
    }
}

private struct InfoLine: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.primaryText)
        }
    }
}
