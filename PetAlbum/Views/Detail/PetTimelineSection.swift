import SwiftUI

/// 成长时间线：按年 -> 按天分组
struct PetTimelineSection: View {
    @EnvironmentObject private var store: AlbumStore
    let pet: Pet
    let items: [MediaItem]

    private var years: [MediaGroup] { store.groupedByYear(items) }

    var body: some View {
        if items.isEmpty {
            EmptyGlassState(
                systemImage: "photo.on.rectangle",
                title: "还没有影像",
                message: "这只宠物名下暂时没有照片。"
            )
        } else {
            VStack(spacing: 22) {
                ForEach(years) { year in
                    YearTimelineBlock(pet: pet, year: year)
                }
            }
        }
    }
}

private struct YearTimelineBlock: View {
    @EnvironmentObject private var store: AlbumStore
    let pet: Pet
    let year: MediaGroup

    private var days: [MediaGroup] { store.groupedByDay(year.items) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(year.title)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text("\(year.items.count) 条")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                Spacer()
                if !ageLabel.isEmpty {
                    Text(ageLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.accentDeep)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.accentSoft.opacity(0.7), in: Capsule())
                }
            }

            VStack(spacing: 16) {
                ForEach(days) { day in
                    DayRow(pet: pet, day: day)
                }
            }
        }
    }

    private var ageLabel: String {
        guard let birthday = pet.birthday,
              let first = year.items.first?.creationDate else { return "" }
        return Pet.ageText(from: birthday, to: first) ?? ""
    }
}

private struct DayRow: View {
    let pet: Pet
    let day: MediaGroup

    private var weekday: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEE"
        return f.string(from: day.date)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 3) {
                Text(day.title)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text(weekday)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
            .frame(width: 54, alignment: .leading)
            .padding(.top, 4)

            Circle()
                .fill(Theme.accent.opacity(0.85))
                .frame(width: 7, height: 7)
                .padding(.top, 8)

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(day.items) { item in
                        NavigationLink {
                            MediaDetailView(items: day.items, startID: item.id)
                        } label: {
                            ZStack(alignment: .bottomLeading) {
                                AsyncThumbnail(
                                    assetID: item.id,
                                    targetSize: CGSize(width: 300, height: 300),
                                    cornerRadius: 14
                                )
                                .frame(width: 96, height: 96)

                                if let duration = item.durationText {
                                    DurationBadge(text: duration)
                                        .padding(5)
                                }
                            }
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - 网格

struct PetGridSection: View {
    let items: [MediaItem]

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 8)]

    var body: some View {
        if items.isEmpty {
            EmptyGlassState(
                systemImage: "square.grid.2x2",
                title: "还没有影像",
                message: "这只宠物名下暂时没有照片。"
            )
        } else {
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(items) { item in
                    NavigationLink {
                        MediaDetailView(items: items, startID: item.id)
                    } label: {
                        ZStack(alignment: .bottomLeading) {
                            AsyncThumbnail(
                                assetID: item.id,
                                targetSize: CGSize(width: 260, height: 260),
                                cornerRadius: 14
                            )
                            .aspectRatio(1, contentMode: .fill)

                            if let duration = item.durationText {
                                DurationBadge(text: duration)
                                    .padding(5)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
    }
}

// MARK: - 里程碑

struct MilestoneSection: View {
    @EnvironmentObject private var store: AlbumStore
    let pet: Pet
    let items: [MediaItem]

    private var milestones: [Milestone] { store.milestones(for: pet.id) }

    var body: some View {
        if milestones.isEmpty {
            EmptyGlassState(
                systemImage: "sparkles",
                title: "还没有里程碑",
                message: "影像足够多之后，\n这里会标出它的第一张照片和每年生日。"
            )
        } else {
            VStack(spacing: 14) {
                ForEach(milestones) { milestone in
                    NavigationLink {
                        MediaDetailView(items: items, startID: milestone.assetID)
                    } label: {
                        HStack(spacing: 12) {
                            AsyncThumbnail(
                                assetID: milestone.assetID,
                                targetSize: CGSize(width: 300, height: 300),
                                cornerRadius: 16
                            )
                            .frame(width: 78, height: 78)

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 5) {
                                    Image(systemName: milestone.symbol)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                    Text(milestone.title)
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .foregroundStyle(Theme.primaryText)
                                }
                                Text(milestone.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.secondaryText)
                                if let age = Pet.ageText(
                                    from: pet.birthday ?? items.first?.creationDate ?? milestone.date,
                                    to: milestone.date
                                ) {
                                    Text(age)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(Theme.accentDeep)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.tertiaryText.opacity(0.6))
                        }
                        .padding(10)
                        .glassSurface(cornerRadius: 20)
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
    }
}
