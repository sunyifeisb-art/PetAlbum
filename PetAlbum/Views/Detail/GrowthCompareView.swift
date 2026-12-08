import SwiftUI

/// 成长对比：把「第一次见到它」和「最近的样子」摆在一起
/// 这是整个 App 的核心目的——一眼看到它从多大长到多大
struct GrowthCompareView: View {
    @EnvironmentObject private var store: AlbumStore
    let petID: UUID

    @Environment(\.dismiss) private var dismiss

    @State private var mode: CompareMode = .sideBySide

    private var pet: Pet? { store.pet(with: petID) }
    private var items: [MediaItem] { store.media(for: petID) }

    private var first: MediaItem? { items.first }
    private var latest: MediaItem? { items.last }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let pet, let first, let latest, first.id != latest.id {
                        stage(pet: pet, first: first, latest: latest)

                        if mode == .sideBySide {
                            HStack(spacing: 12) {
                                compareCard(
                                    item: first,
                                    title: "第一次",
                                    pet: pet,
                                    tint: Theme.tertiaryText
                                )
                                compareCard(
                                    item: latest,
                                    title: "最近",
                                    pet: pet,
                                    tint: Theme.accent
                                )
                            }
                            .padding(.horizontal, 18)
                        }

                        if let growth = growthLine(pet: pet) {
                            VStack(alignment: .leading, spacing: 12) {
                                GlassSectionHeader(
                                    title: "成长线",
                                    subtitle: "按年份各取一张"
                                )
                                ScrollView(.horizontal) {
                                    HStack(spacing: 12) {
                                        ForEach(growth) { node in
                                            VStack(spacing: 6) {
                                                AsyncThumbnail(
                                                    assetID: node.item.id,
                                                    targetSize: CGSize(width: 400, height: 400),
                                                    cornerRadius: 18
                                                )
                                                .frame(width: 118, height: 118)

                                                Text(node.label)
                                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                    .foregroundStyle(Theme.primaryText)
                                                if let age = node.age {
                                                    Text(age)
                                                        .font(.system(size: 10, weight: .medium))
                                                        .foregroundStyle(Theme.accentDeep)
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 18)
                                }
                                .scrollIndicators(.hidden)
                            }
                        }
                    } else {
                        EmptyGlassState(
                            systemImage: "arrow.left.and.right",
                            title: "还比不了",
                            message: "至少要有两张不同时期的照片，\n才能看出变化。"
                        )
                        .padding(.horizontal, 18)
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground())
            .navigationTitle("成长对比")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    // MARK: - 并排 / 叠加

    @ViewBuilder
    private func stage(pet: Pet, first: MediaItem, latest: MediaItem) -> some View {
        VStack(spacing: 14) {
            Picker("对比方式", selection: $mode) {
                ForEach(CompareMode.allCases) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 18)

            if mode == .overlay {
                SliderCompare(
                    beforeID: first.id,
                    afterID: latest.id
                )
                .frame(height: 380)
                .padding(.horizontal, 18)
            }

            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(summaryText(pet: pet, first: first, latest: latest))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 18)
        }
    }

    private func compareCard(
        item: MediaItem,
        title: String,
        pet: Pet,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                AsyncThumbnail(
                    assetID: item.id,
                    targetSize: CGSize(width: 700, height: 700),
                    cornerRadius: 20
                )
                .aspectRatio(1, contentMode: .fill)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.42), in: Capsule())
                    .padding(8)
            }

            Text(shortDate(item.creationDate))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.primaryText)

            if let age = ageText(pet: pet, at: item.creationDate) {
                Text(age)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(tint)
            }
        }
    }

    // MARK: - 数据

    private struct GrowthNode: Identifiable {
        let id: String
        let label: String
        let age: String?
        let item: MediaItem
    }

    /// 每年取一张：优先取该年最后一张，能看到这一年长成什么样
    private func growthLine(pet: Pet) -> [GrowthNode]? {
        guard !items.isEmpty else { return nil }
        let calendar = Calendar.current
        var byYear: [Int: MediaItem] = [:]
        for item in items {
            let year = calendar.component(.year, from: item.creationDate)
            byYear[year] = item
        }
        guard byYear.count >= 2 else { return nil }

        return byYear.keys.sorted().compactMap { year in
            guard let item = byYear[year] else { return nil }
            return GrowthNode(
                id: "\(year)",
                label: "\(year) 年",
                age: ageText(pet: pet, at: item.creationDate),
                item: item
            )
        }
    }

    private func ageText(pet: Pet, at date: Date) -> String? {
        let base = pet.birthday ?? pet.firstSeen
        guard let text = Pet.ageText(from: base, to: date) else { return nil }
        return pet.birthday != nil ? "那时 \(text)" : "第 \(text)"
    }

    private func summaryText(pet: Pet, first: MediaItem, latest: MediaItem) -> String {
        let days = Calendar.current.dateComponents(
            [.day],
            from: first.creationDate,
            to: latest.creationDate
        ).day ?? 0
        if days < 1 { return "这些影像都拍在同一天" }
        if days < 60 { return "从第一张到现在，\(days) 天" }
        let months = days / 30
        if months < 24 { return "从第一张到现在，\(months) 个月" }
        return String(format: "从第一张到现在，%.1f 年", Double(days) / 365.0)
    }

    private func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: date)
    }
}

enum CompareMode: String, CaseIterable, Identifiable {
    case sideBySide
    case overlay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sideBySide: return "并排"
        case .overlay: return "滑动对比"
        }
    }
}

// MARK: - 滑动对比

/// 拖动分割线看同一只宠物两个时期的变化
private struct SliderCompare: View {
    let beforeID: String
    let afterID: String

    @State private var ratio: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width

            ZStack(alignment: .leading) {
                AsyncThumbnail(
                    assetID: afterID,
                    targetSize: CGSize(width: 900, height: 900),
                    cornerRadius: 24
                )

                AsyncThumbnail(
                    assetID: beforeID,
                    targetSize: CGSize(width: 900, height: 900),
                    cornerRadius: 0
                )
                .frame(width: width * ratio, alignment: .leading)
                .clipped()
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 24,
                        bottomLeadingRadius: 24,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                )

                Rectangle()
                    .fill(.white.opacity(0.9))
                    .frame(width: 2)
                    .offset(x: width * ratio - 1)
                    .allowsHitTesting(false)

                Circle()
                    .fill(.white)
                    .frame(width: 30, height: 30)
                    .overlay {
                        Image(systemName: "arrow.left.and.right")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.black.opacity(0.55))
                    }
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                    .offset(x: width * ratio - 15)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let next = value.location.x / max(width, 1)
                        ratio = min(max(next, 0.02), 0.98)
                    }
            )
        }
    }
}
