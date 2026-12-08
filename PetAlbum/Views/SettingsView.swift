import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AlbumStore
    @Environment(\.dismiss) private var dismiss
    @State private var showClearConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let date = store.lastScanDate {
                        HStack {
                            Text("上次扫描")
                            Spacer()
                            Text(dateText(date))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Button {
                        store.startScan()
                        dismiss()
                    } label: {
                        Label("重新扫描相册", systemImage: "arrow.clockwise")
                    }
                } header: {
                    Text("扫描")
                } footer: {
                    Text("重新扫描会按当前设置重新识别并归类全部影像。")
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("识别严格度")
                            Spacer()
                            Text(String(format: "%.2f", store.distanceThreshold))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(
                            value: Binding(
                                get: { Double(store.distanceThreshold) },
                                set: { store.distanceThreshold = Float($0) }
                            ),
                            in: 0.5...1.5,
                            step: 0.05
                        )
                        Text("数值越小越严格：同一只宠物更容易被拆开；数值越大越宽松：不同的宠物可能被并成一只。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("时间跨度上限")
                            Spacer()
                            Text("\(store.maxDayGap) 天")
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(store.maxDayGap) },
                                set: { store.maxDayGap = Int($0) }
                            ),
                            in: 90...1095,
                            step: 30
                        )
                        Text("相邻两次出现间隔超过这个天数，就不再认为是同一只。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("归类参数")
                }

                Section {
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("清空识别结果", systemImage: "trash")
                    }
                } footer: {
                    Text("只清除 App 内的识别数据，不会删除系统相册里的任何照片。")
                }

                Section {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text(Bundle.main.appVersion)
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("所有识别均在本机通过 Apple Vision 完成，不上传任何影像。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .confirmationDialog(
                "清空所有识别结果？",
                isPresented: $showClearConfirm,
                titleVisibility: .visible
            ) {
                Button("清空", role: .destructive) {
                    store.clearResults()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("清空后可以重新扫描。系统相册不受影响。")
            }
        }
    }

    private func dateText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }
}

extension Bundle {
    var appVersion: String {
        let short = infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
