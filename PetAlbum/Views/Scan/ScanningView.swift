import SwiftUI

struct ScanningView: View {
    @EnvironmentObject private var store: AlbumStore

    @State private var rotate = false
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 30) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Theme.accentWarm.opacity(0.22))
                    .frame(width: 200, height: 200)
                    .blur(radius: 30)
                    .scaleEffect(pulse ? 1.08 : 0.94)

                Circle()
                    .trim(from: 0, to: max(0.02, store.phase.progress))
                    .stroke(
                        AngularGradient(
                            colors: [Theme.accent, Theme.accentWarm, Theme.accent],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 9, lineCap: .round)
                    )
                    .frame(width: 158, height: 158)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.35), value: store.phase.progress)

                Circle()
                    .stroke(Theme.accent.opacity(0.12), lineWidth: 9)
                    .frame(width: 158, height: 158)

                VStack(spacing: 2) {
                    Text(percentText)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                        .contentTransition(.numericText())
                    Text("已识别")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                }

                Circle()
                    .fill(Theme.accent)
                    .frame(width: 9, height: 9)
                    .offset(y: -79)
                    .rotationEffect(.degrees(rotate ? 360 : 0))
            }
            .onAppear {
                withAnimation(.linear(duration: 2.4).repeatForever(autoreverses: false)) {
                    rotate = true
                }
                withAnimation(.easeInOut(duration: 2.0).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }

            VStack(spacing: 10) {
                Text(store.phase.title)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText())

                Text(hintText)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .padding(.horizontal, 34)
            }

            Spacer()

            SecondaryGlassButton(title: "暂停扫描", systemImage: "pause.circle") {
                Haptics.tap()
                store.cancelScan()
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 30)
        }
    }

    private var percentText: String {
        let p = store.phase.progress
        if p <= 0 { return "—" }
        return "\(Int(p * 100))%"
    }

    private var hintText: String {
        switch store.phase {
        case .requestingPermission:
            return "第一次使用需要允许访问相册。\n影像不会离开这台设备。"
        case .listingAssets:
            return "正在读取相册索引，马上开始识别。"
        case .analyzing:
            return "正在用本机 Vision 模型识别猫狗，\n首次扫描会久一点，之后会快很多。"
        case .clustering:
            return "正在把同一只宠物的照片聚到一起。"
        default:
            return "准备中…"
        }
    }
}
