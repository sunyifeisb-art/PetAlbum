import SwiftUI

/// 宠物总览：一只宠物一张卡
struct PetGridView: View {
    @EnvironmentObject private var store: AlbumStore

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                summaryHeader

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(store.pets) { pet in
                        NavigationLink {
                            PetTimelineView(petID: pet.id)
                        } label: {
                            PetCard(pet: pet)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
    }

    private var summaryHeader: some View {
        HStack(spacing: 14) {
            StatBadge(
                value: "\(store.pets.count)",
                label: "只宠物",
                symbol: "pawprint.fill"
            )
            StatBadge(
                value: "\(store.mediaItems.count)",
                label: "张影像",
                symbol: "photo.on.rectangle.angled"
            )
            StatBadge(
                value: store.pets.isEmpty ? "0" : "\(store.pets.map(\.spanDays).max() ?? 0)",
                label: "最长跨度/天",
                symbol: "calendar"
            )
        }
        .padding(.top, 4)
    }
}

struct StatBadge: View {
    let value: String
    let label: String
    let symbol: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 15))
                .foregroundStyle(Theme.accent)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct PetCard: View {
    let pet: Pet

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if let coverID = pet.coverAssetID,
                   let image = PhotoLibraryService.shared.thumbnail(
                       for: coverID,
                       size: CGSize(width: 400, height: 400)
                   ) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 160)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Theme.accentSoft)
                        .frame(height: 160)
                        .overlay(
                            Image(systemName: pet.species.symbolName)
                                .font(.system(size: 32))
                                .foregroundStyle(Theme.accent.opacity(0.5))
                        )
                }

                HStack(spacing: 3) {
                    Image(systemName: pet.species.symbolName)
                        .font(.system(size: 10))
                    Text("\(pet.totalCount)")
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .padding(8)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(pet.name)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)

                Text("陪伴了 \(pet.spanDescription)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 3)
    }
}
