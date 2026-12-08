import SwiftUI

/// 视频时长角标
struct DurationBadge: View {
    let text: String
    var systemImage: String = "play.fill"

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.system(size: 8, weight: .bold))
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(.black.opacity(0.42), in: Capsule())
    }
}

/// 网格里的单张影像
struct MediaCell: View {
    let item: MediaItem
    var side: CGFloat = 110
    var showsFavorite: Bool = true

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncThumbnail(
                assetID: item.id,
                targetSize: CGSize(width: side * 2, height: side * 2),
                cornerRadius: 16
            )
            .frame(width: side, height: side)

            if let duration = item.durationText {
                DurationBadge(text: duration)
                    .padding(6)
            }

            if showsFavorite, item.isFavorite {
                Image(systemName: "heart.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Theme.accent, in: Circle())
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 爱心开关
struct FavoriteButton: View {
    let isOn: Bool
    var size: CGFloat = 15
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Image(systemName: isOn ? "heart.fill" : "heart")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(isOn ? Theme.accent : Theme.secondaryText)
                .contentTransition(.symbolEffect(.replace))
        }
    }
}
