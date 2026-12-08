import SwiftUI

/// 扫描进度页
struct ScanningView: View {
    @EnvironmentObject private var store: AlbumStore
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.10))
                    .frame(width: 160, height: 160)
                    .scaleEffect(pulse ? 1.08 : 0.94)
                    .animation(
                        .easeInOut(duration: 1.6).repeatForever(autoreverses: true),
                        value: pulse
                    )

                Circle()
                    .trim(from: 0, to: max(0.02, store.phase.progress))
                    .stroke(
                        Theme.accent,
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .frame(width: 130, height: 130)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.3), value: store.phase.progress)

                VStack(spacing: 2) {
                    Text("\(Int(store.phase.progress * 100))")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                    Text("%")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .onAppear { pulse = true }

            VStack(spacing: 8) {
                Text(store.phase.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)

                Text("首次扫描需要识别整本相册，\n照片多的话请耐心等一会儿。")
                    .font(.system(size: 13))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.secondaryText)
                    .lineSpacing(3)
            }

            Spacer()

            Button {
                store.cancelScan()
            } label: {
                Text("取消")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 40)
        }
    }
}
