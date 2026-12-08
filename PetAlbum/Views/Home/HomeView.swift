import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: AlbumStore
    @Binding var showSettings: Bool

    private var sortedPets: [Pet] {
        store.pets.sorted { a, b in
            if a.isFavorite != b.isFavorite { return a.isFavorite }
            return a.totalCount > b.totalCount
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if store.phase.isRunning {
                    ScanProgressBanner(phase: store.phase, progress: store.phase.progress) {
                        store.cancelScan()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                HomeSummaryCard()

                if store.hasLibraryChanges {
                    LibraryChangedBanner {
                        Haptics.tap()
                        store.startScan()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if store.showFavoritesOnly {
                    let favorites = store.favoriteMedia
                    GlassSectionHeader(title: "收藏的瞬间", subtitle: "\(favorites.count) 张")
                    if favorites.isEmpty {
                        EmptyGlassState(
                            systemImage: "heart",
                            title: "还没有收藏",
                            message: "在任意照片上点一下爱心，\n就会收进这里。"
                        )
                    } else {
                        FavoritesStrip(items: favorites)
                    }
                }

                GlassSectionHeader(title: "我的宠物", subtitle: "\(sortedPets.count) 只")

                LazyVStack(spacing: 14) {
                    ForEach(sortedPets) { pet in
                        NavigationLink(value: pet) {
                            PetRowCard(pet: pet)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .navigationTitle("宠物相册")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 10) {
                    Button {
                        Haptics.select()
                        withAnimation(.easeInOut(duration: 0.25)) {
                            store.showFavoritesOnly.toggle()
                        }
                    } label: {
                        Image(systemName: store.showFavoritesOnly ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(store.showFavoritesOnly ? Theme.accent : Theme.secondaryText)
                    }
                    Button {
                        Haptics.tap()
                        showSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
        }
    }
}

// MARK: - 后台更新中

private struct ScanProgressBanner: View {
    let phase: ScanPhase
    let progress: Double
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .stroke(Theme.accent.opacity(0.18), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: max(progress, 0.02))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.25), value: progress)
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(phase.title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text(progressDetail)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }

            Spacer(minLength: 6)

            Button(action: onCancel) {
                Text("暂停")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.separator.opacity(0.5), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(12)
        .glassSurface(cornerRadius: 20)
    }

    private var progressDetail: String {
        if case .analyzing(let done, let total) = phase, total > 0 {
            return "(done) / (total) · 可以继续浏览"
        }
        return "可以继续浏览，完成后自动更新"
    }
}

// MARK: - 相册有新内容

private struct LibraryChangedBanner: View {
    let onRescan: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accentSoft, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("相册里有新影像")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text("更新一下，把新拍的也归进来")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }

            Spacer(minLength: 6)

            Button(action: onRescan) {
                Text("更新")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(12)
        .glassSurface(cornerRadius: 20)
    }
}

// MARK: - 顶部总览

struct HomeSummaryCard: View {
    @EnvironmentObject private var store: AlbumStore

    private var photoCount: Int { store.mediaItems.filter { $0.kind == .photo }.count }
    private var videoCount: Int { store.mediaItems.filter { $0.kind == .video }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("影像总览")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.secondaryText)
                    Text("\(store.mediaItems.count)")
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                        .contentTransition(.numericText())
                    Text("条宠物影像")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.tertiaryText)
                }
                Spacer()
                if let first = store.pets.min(by: { $0.firstSeen < $1.firstSeen }),
                   let last = store.pets.max(by: { $0.lastSeen < $1.lastSeen }) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("记录跨度")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.tertiaryText)
                        Text(spanText(from: first.firstSeen, to: last.lastSeen))
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.accentDeep)
                    }
                }
            }

            HStack(spacing: 10) {
                StatChip(icon: "photo", value: "\(photoCount)", label: "照片")
                StatChip(icon: "video", value: "\(videoCount)", label: "视频")
                StatChip(icon: "pawprint", value: "\(store.pets.count)", label: "个体")
            }
        }
        .padding(20)
        .glassSurface(cornerRadius: 28)
    }

    private func spanText(from: Date, to: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: from, to: to).day ?? 0
        if days < 1 { return "同一天" }
        if days < 60 { return "\(days) 天" }
        let months = days / 30
        if months < 24 { return "\(months) 个月" }
        return String(format: "%.1f 年", Double(days) / 365.0)
    }
}

private struct StatChip: View {
    let icon: String
    let value: String
    let label: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(Theme.accentSoft.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - 宠物行卡片

struct PetRowCard: View {
    let pet: Pet

    var body: some View {
        HStack(spacing: 14) {
            ZStack(alignment: .bottomTrailing) {
                if let cover = pet.coverAssetID {
                    AsyncThumbnail(
                        assetID: cover,
                        targetSize: CGSize(width: 200, height: 200),
                        cornerRadius: 20
                    )
                    .frame(width: 78, height: 78)
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Theme.tint(for: pet.species).opacity(0.22))
                        .frame(width: 78, height: 78)
                        .overlay {
                            Image(systemName: pet.species.symbolName)
                                .font(.system(size: 26))
                                .foregroundStyle(Theme.tint(for: pet.species))
                        }
                }
                if pet.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(5)
                        .background(Theme.accent, in: Circle())
                        .offset(x: 4, y: 4)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(pet.name)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                    Text(pet.species.displayName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.tint(for: pet.species))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.tint(for: pet.species).opacity(0.14), in: Capsule())
                }

                Text(subtitleLine)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label("\(pet.photoCount)", systemImage: "photo")
                    Label("\(pet.videoCount)", systemImage: "video")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.tertiaryText)
                .labelStyle(.titleAndIcon)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.tertiaryText.opacity(0.7))
        }
        .padding(12)
        .glassSurface(cornerRadius: 24)
    }

    /// 没填生日时 ageDescription 就是 spanDescription，直接拼会重复成「1.2 年 · 1.2 年的记录」
    private var subtitleLine: String {
        if pet.birthday != nil {
            return "\(pet.ageDescription) · \(pet.spanDescription)的记录"
        }
        return "\(pet.spanDescription)的记录"
    }
}

// MARK: - 收藏横向条

struct FavoritesStrip: View {
    @EnvironmentObject private var store: AlbumStore
    let items: [MediaItem]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(items.prefix(20)) { item in
                    NavigationLink {
                        MediaDetailView(items: items, startID: item.id)
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            AsyncThumbnail(
                                assetID: item.id,
                                targetSize: CGSize(width: 320, height: 320),
                                cornerRadius: 18
                            )
                            .frame(width: 116, height: 116)

                            if let duration = item.durationText {
                                Text(duration)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(.black.opacity(0.45), in: Capsule())
                                    .padding(6)
                            }
                        }
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            .padding(.horizontal, 2)
        }
        .scrollIndicators(.hidden)
    }
}
