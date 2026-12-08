import SwiftUI

/// 单只宠物的成长时间线
struct PetTimelineView: View {
    @EnvironmentObject private var store: AlbumStore
    let petID: UUID

    @State private var showAll = false
    @State private var renameSheet = false
    @State private var newName = ""

    private var pet: Pet? { store.pet(with: petID) }
    private var items: [MediaItem] { store.media(for: petID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if let pet = pet {
                    header(pet)
                    milestones
                    timeline
                } else {
                    Text("这只宠物已被移除")
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.top, 60)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(pet?.name ?? "成长轨迹")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        newName = pet?.name ?? ""
                        renameSheet = true
                    } label: {
                        Label("重命名", systemImage: "pencil")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $renameSheet) {
            RenameSheet(name: $newName) {
                store.rename(petID: petID, to: newName)
            }
        }
    }

    // MARK: - 头部

    private func header(_ pet: Pet) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let coverID = pet.coverAssetID,
               let image = PhotoLibraryService.shared.thumbnail(
                   for: coverID,
                   size: CGSize(width: 900, height: 900)
               ) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 240)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pet.name)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.white)
                            Text("\(pet.species.displayName) · 陪伴 \(pet.spanDescription)")
                                .font(.system(size: 13))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            LinearGradient(
                                colors: [.clear, .black.opacity(0.55)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
            }

            HStack(spacing: 10) {
                MiniStat(value: "\(pet.photoCount)", label: "照片")
                MiniStat(value: "\(pet.videoCount)", label: "视频")
                MiniStat(value: "\(pet.spanDays)", label: "天数跨度")
            }
        }
    }

    // MARK: - 里程碑

    private var milestones: some View {
        let list = store.milestones(for: petID)
        return Group {
            if !list.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(text: "成长里程碑")

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(list) { milestone in
                                MilestoneCard(milestone: milestone)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 时间线

    private var timeline: some View {
        let displayItems = showAll ? items : Array(items.prefix(30))
        let grouped = store.groupedByMonth(displayItems)

        return VStack(alignment: .leading, spacing: 18) {
            HStack {
                SectionTitle(text: "成长轨迹")
                Spacer()
                Text("\(items.count) 张")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiaryText)
            }

            ForEach(grouped, id: \.key) { group in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 6, height: 6)
                        Text(group.key)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                    }

                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3),
                        spacing: 4
                    ) {
                        ForEach(group.items) { item in
                            NavigationLink {
                                MediaDetailView(item: item)
                            } label: {
                                MediaThumb(item: item, side: 118)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if !showAll && items.count > 30 {
                Button {
                    showAll = true
                } label: {
                    Text("查看全部 \(items.count) 张")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }
}

// MARK: - 子组件

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(Theme.primaryText)
    }
}

struct MiniStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct MilestoneCard: View {
    let milestone: Milestone

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let image = PhotoLibraryService.shared.thumbnail(
                for: milestone.assetID,
                size: CGSize(width: 300, height: 300)
            ) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 132, height: 132)
                    .clipped()
            } else {
                Rectangle()
                    .fill(Theme.accentSoft)
                    .frame(width: 132, height: 132)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text(milestone.subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(width: 132, alignment: .leading)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct MediaThumb: View {
    let item: MediaItem
    let side: CGFloat

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let image = PhotoLibraryService.shared.thumbnail(
                for: item.id,
                size: CGSize(width: side * 2, height: side * 2)
            ) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: side, height: side)
                    .clipped()
            } else {
                Rectangle()
                    .fill(Theme.accentSoft)
                    .frame(width: side, height: side)
            }

            if item.kind == .video {
                HStack(spacing: 2) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 8))
                    Text(durationText)
                        .font(.system(size: 10, weight: .medium))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.black.opacity(0.45))
                .clipShape(Capsule())
                .padding(5)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private var durationText: String {
        let seconds = Int(item.duration)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

struct RenameSheet: View {
    @Binding var name: String
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("宠物名字") {
                    TextField("例如：豆豆", text: $name)
                        .focused($focused)
                }
            }
            .navigationTitle("重命名")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.height(220)])
    }
}
