import SwiftUI

struct PetDetailView: View {
    @EnvironmentObject private var store: AlbumStore
    @Environment(\.dismiss) private var dismissSelf
    let petID: UUID

    @State private var tab: DetailTab = .timeline
    @State private var showRename = false
    @State private var showBirthday = false
    @State private var draftName = ""
    @State private var draftNote = ""
    @State private var showNoteEditor = false
    @State private var showMerge = false
    @State private var showCompare = false

    private var pet: Pet? { store.pet(with: petID) }
    private var items: [MediaItem] { store.media(for: petID) }

    var body: some View {
        ScrollView {
            if let pet {
                VStack(spacing: 18) {
                    PetHeroCard(
                        pet: pet,
                        onRename: {
                            draftName = pet.name
                            showRename = true
                        },
                        onBirthday: { showBirthday = true },
                        onFavorite: { store.toggleFavorite(petID: petID) }
                    )

                    if !pet.note.isEmpty {
                        NoteCard(note: pet.note) {
                            draftNote = pet.note
                            showNoteEditor = true
                        }
                    }

                    if items.count >= 2 {
                        CompareEntryCard(
                            first: items.first,
                            latest: items.last,
                            pet: pet
                        ) {
                            showCompare = true
                        }
                    }

                    if let busiest = store.statistics(for: petID).busiestMonth,
                       busiest.count > 0 {
                        BusiestMonthCard(month: busiest, pet: pet)
                    }

                    Picker("视图", selection: $tab) {
                        ForEach(DetailTab.allCases) { t in
                            Text(t.title).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 2)

                    switch tab {
                    case .timeline:
                        PetTimelineSection(pet: pet, items: items)
                    case .grid:
                        PetGridSection(items: items)
                    case .milestones:
                        MilestoneSection(pet: pet, items: items)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 30)
            } else {
                EmptyGlassState(
                    systemImage: "questionmark.circle",
                    title: "找不到这只宠物",
                    message: "记录可能已经被重新扫描覆盖。"
                )
                .padding(.horizontal, 18)
            }
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground())
        .navigationTitle(pet?.name ?? "宠物")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        draftName = pet?.name ?? ""
                        showRename = true
                    } label: {
                        Label("重命名", systemImage: "character.cursor.ibeam")
                    }
                    Button {
                        showBirthday = true
                    } label: {
                        Label("设置生日", systemImage: "birthday.cake")
                    }
                    Button {
                        draftNote = pet?.note ?? ""
                        showNoteEditor = true
                    } label: {
                        Label("编辑备注", systemImage: "text.alignleft")
                    }
                    Button {
                        if let pet { store.toggleFavorite(petID: pet.id) }
                    } label: {
                        Label(pet?.isFavorite == true ? "取消收藏" : "收藏", systemImage: "heart")
                    }

                    if store.pets.count > 1 {
                        Divider()
                        Button {
                            showMerge = true
                        } label: {
                            Label("合并到另一只", systemImage: "arrow.triangle.merge")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 15, weight: .semibold))
                }
            }
        }
        .alert("给它起个名字", isPresented: $showRename) {
            TextField("名字", text: $draftName)
            Button("取消", role: .cancel) {}
            Button("保存") {
                store.rename(petID: petID, to: draftName)
            }
        }
        .sheet(isPresented: $showBirthday) {
            BirthdaySheet(pet: pet) { date in
                store.setBirthday(petID: petID, birthday: date)
            }
        }
        .sheet(isPresented: $showNoteEditor) {
            NoteEditorSheet(note: $draftNote) {
                store.setNote(petID: petID, note: draftNote)
            }
        }
        .sheet(isPresented: $showCompare) {
            GrowthCompareView(petID: petID)
        }
        .sheet(isPresented: $showMerge) {
            MergeSheet(current: pet) { targetID in
                store.merge(petID: petID, into: targetID)
                dismissToRoot()
            }
        }
    }

    /// 合并后这只宠物已经不存在，退回上一级
    private func dismissToRoot() {
        showMerge = false
        dismissSelf()
    }
}

// MARK: - 成长对比入口

private struct CompareEntryCard: View {
    let first: MediaItem?
    let latest: MediaItem?
    let pet: Pet
    var onTap: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            onTap()
        } label: {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    ZStack {
                        if let first {
                            AsyncThumbnail(
                                assetID: first.id,
                                targetSize: CGSize(width: 300, height: 300),
                                cornerRadius: 14
                            )
                            .frame(width: 62, height: 62)
                        }
                    }
                    Image(systemName: "arrow.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.accent)

                    ZStack {
                        if let latest {
                            AsyncThumbnail(
                                assetID: latest.id,
                                targetSize: CGSize(width: 300, height: 300),
                                cornerRadius: 14
                            )
                            .frame(width: 62, height: 62)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("看它长大的样子")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.primaryText)
                        Text("第一次和最近，并排或滑动对比")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(12)
            .glassSurface(cornerRadius: 20, interactive: true)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

// MARK: - 合并

private struct MergeSheet: View {
    @EnvironmentObject private var store: AlbumStore
    @Environment(\.dismiss) private var dismiss
    let current: Pet?
    let onPick: (UUID) -> Void

    private var others: [Pet] {
        store.pets.filter { $0.id != current?.id }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Text("把「\(current?.name ?? "")」的全部影像并到另一只，重复的名字和备注会保留。")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 4)

                    ForEach(others) { pet in
                        Button {
                            Haptics.select()
                            onPick(pet.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                if let cover = pet.coverAssetID {
                                    AsyncThumbnail(
                                        assetID: cover,
                                        targetSize: CGSize(width: 160, height: 160),
                                        cornerRadius: 14
                                    )
                                    .frame(width: 52, height: 52)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pet.name)
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Theme.primaryText)
                                    Text("\(pet.totalCount) 条影像 · \(pet.spanDescription)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.tertiaryText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Theme.tertiaryText)
                            }
                            .padding(10)
                            .glassSurface(cornerRadius: 18)
                        }
                        .buttonStyle(PressableButtonStyle())
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)
            .background(AuroraBackground())
            .navigationTitle("合并到")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

enum DetailTab: String, CaseIterable, Identifiable {
    case timeline
    case grid
    case milestones

    var id: String { rawValue }

    var title: String {
        switch self {
        case .timeline: return "时间线"
        case .grid: return "全部"
        case .milestones: return "里程碑"
        }
    }
}

// MARK: - 头部

struct PetHeroCard: View {
    let pet: Pet
    var onRename: () -> Void
    var onBirthday: () -> Void
    var onFavorite: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .bottomTrailing) {
                if let cover = pet.coverAssetID {
                    AsyncThumbnail(
                        assetID: cover,
                        targetSize: CGSize(width: 900, height: 900),
                        cornerRadius: 26
                    )
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
                } else {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(Theme.tint(for: pet.species).opacity(0.2))
                        .frame(height: 260)
                        .overlay {
                            Image(systemName: pet.species.symbolName)
                                .font(.system(size: 56))
                                .foregroundStyle(Theme.tint(for: pet.species))
                        }
                }

                LinearGradient(
                    colors: [.clear, .black.opacity(0.42)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .allowsHitTesting(false)

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pet.name)
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("\(pet.ageDescription) · \(pet.totalCount) 条影像")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Spacer()
                    Button {
                        Haptics.select()
                        onFavorite()
                    } label: {
                        Image(systemName: pet.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(pet.isFavorite ? Theme.accent : .white)
                            .padding(10)
                            .glassCapsule()
                    }
                }
                .padding(16)
            }
            .frame(height: 260)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))

            HStack(spacing: 10) {
                InfoPill(icon: "photo", text: "\(pet.photoCount) 张照片")
                InfoPill(icon: "video", text: "\(pet.videoCount) 段视频")
                InfoPill(icon: "calendar", text: pet.spanDescription)
            }

            HStack(spacing: 10) {
                SmallActionButton(title: "改名字", icon: "character.cursor.ibeam", action: onRename)
                SmallActionButton(title: pet.birthday == nil ? "设生日" : "改生日", icon: "birthday.cake", action: onBirthday)
            }
        }
    }
}

private struct InfoPill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .glassSurface(cornerRadius: 12)
    }
}

private struct SmallActionButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Theme.accentDeep)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .glassSurface(cornerRadius: 14, interactive: true)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

// MARK: - 备注

private struct NoteCard: View {
    let note: String
    var onEdit: () -> Void

    var body: some View {
        Button(action: onEdit) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "text.alignleft")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 2)
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .glassSurface(cornerRadius: 18)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

// MARK: - 记录最多的月份

private struct BusiestMonthCard: View {
    let month: MonthBucket
    let pet: Pet

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "camera.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Theme.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text("拍得最多的一个月")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.tertiaryText)
                Text("\(monthLabel) · \(month.count) 张")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
            }
            Spacer()
        }
        .padding(14)
        .glassSurface(cornerRadius: 18)
    }

    private var monthLabel: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: month.date)
    }
}

// MARK: - 生日弹窗

struct BirthdaySheet: View {
    let pet: Pet?
    var onSave: (Date?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var hasBirthday = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Toggle("知道它的生日", isOn: $hasBirthday)
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                if hasBirthday {
                    DatePicker(
                        "生日",
                        selection: $date,
                        in: ...Date(),
                        displayedComponents: .date
                    )
                    .datePickerStyle(.graphical)
                    .padding(.horizontal, 12)
                } else {
                    Text("没有生日时，会用相册里最早的一张照片\n估算它的成长跨度。")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.top, 20)
                }

                Spacer()
            }
            .background(AuroraBackground())
            .navigationTitle("设置生日")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(hasBirthday ? date : nil)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if let birthday = pet?.birthday {
                    date = birthday
                    hasBirthday = true
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - 备注编辑

struct NoteEditorSheet: View {
    @Binding var note: String
    var onSave: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                TextEditor(text: $note)
                    .font(.system(size: 15))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .glassSurface(cornerRadius: 18)
                    .padding(18)
                Spacer()
            }
            .background(AuroraBackground())
            .navigationTitle("备注")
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
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
