import Foundation
import SwiftUI
import Photos
import UIKit

/// 扫描阶段
enum ScanPhase: Equatable {
    case idle
    case requestingPermission
    case listingAssets(Int)
    case analyzing(done: Int, total: Int)
    case clustering
    case finished
    case failed(String)

    var isRunning: Bool {
        switch self {
        case .requestingPermission, .listingAssets, .analyzing, .clustering:
            return true
        default:
            return false
        }
    }

    var title: String {
        switch self {
        case .idle: return "准备就绪"
        case .requestingPermission: return "正在申请相册权限"
        case .listingAssets(let count): return "发现 \(count) 张照片和视频"
        case .analyzing(let done, let total):
            return "正在识别宠物影像 \(done)/\(total)"
        case .clustering: return "正在整理成长轨迹"
        case .finished: return "整理完成"
        case .failed(let message): return message
        }
    }

    var progress: Double {
        switch self {
        case .analyzing(let done, let total):
            guard total > 0 else { return 0 }
            return Double(done) / Double(total)
        case .clustering:
            return 0.97
        case .finished:
            return 1
        default:
            return 0
        }
    }
}

/// 全局状态容器
@MainActor
final class AlbumStore: ObservableObject {

    @Published private(set) var pets: [Pet] = []
    @Published private(set) var mediaItems: [MediaItem] = []
    @Published private(set) var phase: ScanPhase = .idle
    @Published private(set) var lastScanDate: Date?
    /// 是否已完成首次引导
    @Published private(set) var hasSeenOnboarding: Bool = false
    /// 收藏筛选（首页用）
    @Published var showFavoritesOnly: Bool = false
    /// 被用户手动移出的影像，重扫时跳过
    @Published private(set) var excludedAssetIDs: [String] = []
    /// 被用户手动改过归属的影像，重扫时沿用原来的宠物
    @Published private(set) var pinnedAssetIDs: [String] = []
    /// 相册有新内容，提示用户可以更新
    @Published private(set) var hasLibraryChanges = false
    /// 上次扫描里因为不在本机而跳过的影像数（iCloud 优化存储）
    @Published private(set) var skippedCloudCount = 0

    /// 识别灵敏度（特征距离阈值），越小越严格
    @Published var distanceThreshold: Float = PetClusterer.defaultDistanceThreshold {
        didSet {
            guard !isLoading else { return }
            saveSettings()
        }
    }
    /// 两次出现之间允许的最大间隔天数
    @Published var maxDayGap: Int = PetClusterer.defaultMaxDayGap {
        didSet {
            guard !isLoading else { return }
            saveSettings()
        }
    }

    /// load() 期间要屏蔽 didSet 回写，否则读出来的设置会被默认值覆盖
    private var isLoading = false

    private let library = PhotoLibraryService.shared
    private var scanTask: Task<Void, Never>?
    /// Task.detached 不继承父任务的取消状态，得自己传一个可跨线程的开关
    private var cancelFlag: CancelFlag?
    /// 扫描代数：旧扫描即使跑完，也不能把结果写进已经重新开始的相册
    private var scanGeneration = 0

    // MARK: - 持久化路径

    private var supportDirectory: URL {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PetAlbum", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    private var petsFile: URL { supportDirectory.appendingPathComponent("pets.json") }
    private var mediaFile: URL { supportDirectory.appendingPathComponent("media.json") }
    private var metaFile: URL { supportDirectory.appendingPathComponent("meta.json") }

    private struct Meta: Codable {
        var lastScanDate: Date?
        var distanceThreshold: Float
        var maxDayGap: Int
        var hasSeenOnboarding: Bool?
        var excludedAssetIDs: [String]?
        var pinnedAssetIDs: [String]?
    }

    init() {
        load()
        library.onChange = { [weak self] in
            guard let self else { return }
            // 只在已有结果时提示；首次扫描由界面自己触发
            guard !self.phase.isRunning else { return }
            self.hasLibraryChanges = true
        }
    }

    // MARK: - 查询

    var hasContent: Bool { !pets.isEmpty }

    func pet(with id: UUID) -> Pet? {
        pets.first { $0.id == id }
    }

    /// 某只宠物的影像，按时间正序（成长顺序）
    func media(for petID: UUID) -> [MediaItem] {
        mediaItems
            .filter { $0.petID == petID }
            .sorted { $0.creationDate < $1.creationDate }
    }

    /// 按年月分组
    func groupedByMonth(_ items: [MediaItem]) -> [(key: String, items: [MediaItem])] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月"

        var order: [String] = []
        var buckets: [String: [MediaItem]] = [:]
        for item in items {
            let key = formatter.string(from: item.creationDate)
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(item)
        }
        return order.map { ($0, buckets[$0] ?? []) }
    }

    // MARK: - 扫描

    func startScanIfNeeded() {
        guard !phase.isRunning, pets.isEmpty else { return }
        startScan()
    }

    func startScan() {
        hasLibraryChanges = false
        // 先叫停上一次：识别跑在 detached 任务里，不继承 cancel，
        // 只 cancel 外层会让旧扫描继续跑完并 apply()，把新结果覆盖掉。
        cancelFlag?.set()
        cancelFlag = nil
        scanTask?.cancel()
        scanTask = nil

        scanGeneration += 1
        scanTask = Task { [weak self] in
            await self?.performScan()
        }
    }

    func cancelScan() {
        cancelFlag?.set()
        scanTask?.cancel()
        scanTask = nil
        cancelFlag = nil
        // 已经归类好的部分保留下来；什么都没有才回到初始态
        phase = hasContent ? .finished : .idle
    }

    private func performScan() async {
        let generation = scanGeneration
        phase = .requestingPermission

        let status = await library.requestAuthorization()
        guard status == .authorized || status == .limited else {
            phase = .failed("没有相册访问权限，请到「设置 → 隐私与安全性 → 照片」中开启")
            return
        }

        // 建索引：把逐张同步查询变成 O(1) 命中，大相册能省掉数万次查询
        library.buildIndex()

        // 用户手动移出过的影像不再参与扫描
        let excluded = Set(excludedAssetIDs)
        let candidates = library.fetchAllMedia().filter { !excluded.contains($0.id) }
        phase = .listingAssets(candidates.count)

        guard !candidates.isEmpty else {
            phase = .finished
            return
        }

        let threshold = distanceThreshold
        let gap = maxDayGap

        let flag = CancelFlag()
        cancelFlag = flag

        // 识别放到后台线程，主线程只负责刷新进度
        let analyzed: (items: [(item: MediaItem, print: [Float]?)], skipped: Int) = await Task.detached(priority: .userInitiated) { [weak self] in
            var output: [(item: MediaItem, print: [Float]?)] = []
            output.reserveCapacity(candidates.count)
            let library = PhotoLibraryService.shared

            var skipped = 0

            for (index, candidate) in candidates.enumerated() {
                // 取消时保留已识别的部分，不白扫
                if flag.isSet { break }

                guard let cgImage = library.requestAnalysisImage(for: candidate.id) else {
                    // 开了 iCloud 优化存储、原图不在本机：跳过并计数，别让它拖死扫描
                    skipped += 1
                    continue
                }
                if let result = AnimalDetector.detect(in: cgImage) {
                    var item = candidate
                    item.species = result.species
                    item.confidence = result.confidence
                    output.append((item, result.featurePrint))
                }

                // 每 10 张回主线程更新一次进度
                let processed = index + 1
                if processed % 10 == 0 || processed == candidates.count {
                    await self?.updateProgress(done: processed, total: candidates.count)
                }
            }
            return (output, skipped)
        }.value

        phase = .clustering
        skippedCloudCount = analyzed.skipped
        // 索引已完成使命，释放掉省内存
        library.releaseIndex()

        let analyzedItems = analyzed.items

        guard !analyzedItems.isEmpty else {
            guard generation == scanGeneration else { return }
            // 一张都没识别到，但用户手动填过的东西不能丢：保留原有宠物
            if pets.isEmpty {
                mediaItems = []
            }
            lastScanDate = Date()
            phase = .finished
            save()
            return
        }

        let items = analyzedItems.map { $0.item }
        let prints = analyzedItems.map { $0.print }

        // 聚类同样放到后台
        let assignments = await Task.detached(priority: .userInitiated) {
            PetClusterer.cluster(
                items: items,
                prints: prints,
                distanceThreshold: threshold,
                maxDayGap: gap,
                minClusterSize: 2
            )
        }.value

        // 这一轮扫描已经被新一轮取代：结果作废，别覆盖新数据
        guard generation == scanGeneration else { return }
        apply(assignments: assignments, detected: items)
    }

    /// 后台线程回调进度（切回主线程）
    private func updateProgress(done: Int, total: Int) async {
        phase = .analyzing(done: done, total: total)
    }

    private func apply(assignments: [Int], detected: [MediaItem]) {
        // 1. 先把这次识别结果按簇归组，同时继承老数据的收藏状态
        var clusterItems: [Int: [MediaItem]] = [:]
        var oldFavoriteByAsset: [String: Bool] = [:]
        for item in mediaItems {
            oldFavoriteByAsset[item.id] = item.isFavorite
        }

        for (index, clusterID) in assignments.enumerated() where clusterID >= 0 {
            // 聚类结果与影像一一对应，这里仍守住边界：越界直接崩，代价太大
            guard detected.indices.contains(index) else { continue }
            var item = detected[index]
            // 收藏是用户手动标的，重扫不能丢
            if let fav = oldFavoriteByAsset[item.id] {
                item.isFavorite = fav
            }
            clusterItems[clusterID, default: []].append(item)
        }

        // 用户手动改过归属的影像，记下它原本属于谁，重扫后要还回去
        var pinnedTarget: [String: UUID] = [:]
        if !pinnedAssetIDs.isEmpty {
            let pinned = Set(pinnedAssetIDs)
            for item in mediaItems where pinned.contains(item.id) {
                if let petID = item.petID { pinnedTarget[item.id] = petID }
            }
        }

        // 2. 老宠物按「影像重叠度」配对到新簇：重叠最多的就是同一只
        var oldAssetsByPet: [UUID: Set<String>] = [:]
        for item in mediaItems {
            if let petID = item.petID {
                oldAssetsByPet[petID, default: []].insert(item.id)
            }
        }
        var usedOldPets = Set<UUID>()
        var inherited: [Int: Pet] = [:]

        for (clusterID, items) in clusterItems {
            let assetIDs = Set(items.map(\.id))
            var best: (petID: UUID, overlap: Int)?
            for (petID, oldAssets) in oldAssetsByPet where !usedOldPets.contains(petID) {
                let overlap = oldAssets.intersection(assetIDs).count
                if overlap > 0, overlap > (best?.overlap ?? 0) {
                    best = (petID, overlap)
                }
            }
            guard let best,
                  let oldPet = pets.first(where: { $0.id == best.petID }) else { continue }
            usedOldPets.insert(best.petID)

            // 3. 继承用户手填的一切：名字、生日、备注、收藏、封面
            var pet = oldPet
            if let cover = pet.coverAssetID, !assetIDs.contains(cover) {
                pet.coverAssetID = items.min(by: { $0.creationDate < $1.creationDate })?.id
            }
            inherited[clusterID] = pet
        }

        // 4. 重建每只宠物的统计
        var petByCluster: [Int: Pet] = [:]
        var updated = detected
        var indexByAsset: [String: Int] = [:]
        for (index, item) in updated.enumerated() {
            indexByAsset[item.id] = index
        }

        var autoNameIndex = 0
        for (clusterID, items) in clusterItems {
            let sorted = items.sorted { $0.creationDate < $1.creationDate }
            guard let first = sorted.first, let last = sorted.last else { continue }

            var pet: Pet
            if let old = inherited[clusterID] {
                pet = old
            } else {
                pet = Pet(
                    name: defaultName(for: first.species, existing: autoNameIndex),
                    species: first.species,
                    coverAssetID: first.id,
                    firstSeen: first.creationDate,
                    lastSeen: last.creationDate,
                    photoCount: 0,
                    videoCount: 0
                )
                autoNameIndex += 1
            }

            pet.species = first.species
            pet.firstSeen = first.creationDate
            pet.lastSeen = last.creationDate
            pet.photoCount = sorted.filter { $0.kind == .photo }.count
            pet.videoCount = sorted.filter { $0.kind == .video }.count
            if pet.coverAssetID == nil || !items.contains(where: { $0.id == pet.coverAssetID }) {
                pet.coverAssetID = first.id
            }

            for item in sorted {
                if let index = indexByAsset[item.id] {
                    updated[index].petID = pet.id
                }
            }
            petByCluster[clusterID] = pet
        }

        var newPets = petByCluster.values.sorted { $0.totalCount > $1.totalCount }

        // 5. 把用户手动指定过归属的影像还回原宠物，并重算受影响的两边
        if !pinnedTarget.isEmpty {
            let livingIDs = Set(newPets.map(\.id))
            var touched = Set<UUID>()
            for index in updated.indices {
                guard let target = pinnedTarget[updated[index].id],
                      livingIDs.contains(target),
                      updated[index].petID != target else { continue }
                if let old = updated[index].petID { touched.insert(old) }
                updated[index].petID = target
                touched.insert(target)
            }
            for petID in touched {
                guard let petIndex = newPets.firstIndex(where: { $0.id == petID }) else { continue }
                let owned = updated.filter { $0.petID == petID }
                guard let first = owned.min(by: { $0.creationDate < $1.creationDate }),
                      let last = owned.max(by: { $0.creationDate < $1.creationDate }) else {
                    continue
                }
                newPets[petIndex].firstSeen = first.creationDate
                newPets[petIndex].lastSeen = last.creationDate
                newPets[petIndex].photoCount = owned.filter { $0.kind == .photo }.count
                newPets[petIndex].videoCount = owned.filter { $0.kind == .video }.count
                if let cover = newPets[petIndex].coverAssetID,
                   !owned.contains(where: { $0.id == cover }) {
                    newPets[petIndex].coverAssetID = first.id
                }
            }
            // 被搬空的宠物要清掉
            let emptied = newPets.filter { pet in
                !updated.contains { $0.petID == pet.id }
            }
            if !emptied.isEmpty {
                newPets.removeAll { pet in emptied.contains { $0.id == pet.id } }
            }
        }

        mediaItems = updated.filter { $0.petID != nil }
        pets = Array(newPets)
        lastScanDate = Date()
        phase = .finished
        save()
    }

    private func defaultName(for species: AnimalSpecies, existing: Int) -> String {
        switch species {
        case .cat: return existing == 0 ? "我的猫" : "猫咪 \(existing + 1)"
        case .dog: return existing == 0 ? "我的狗" : "狗狗 \(existing + 1)"
        case .other: return "小家伙 \(existing + 1)"
        }
    }

    // MARK: - 编辑

    func rename(petID: UUID, to name: String) {
        guard let index = pets.firstIndex(where: { $0.id == petID }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        pets[index].name = trimmed
        pets[index].isUserNamed = true
        save()
    }

    func setCover(petID: UUID, assetID: String) {
        guard let index = pets.firstIndex(where: { $0.id == petID }) else { return }
        pets[index].coverAssetID = assetID
        save()
    }

    /// 把某张影像从这只宠物移出去（识别错了的兜底）
    /// 记入排除名单，重扫时不会再把它拉回来
    func removeMedia(assetID: String) {
        guard let index = mediaItems.firstIndex(where: { $0.id == assetID }) else { return }
        let petID = mediaItems[index].petID
        mediaItems.remove(at: index)
        if !excludedAssetIDs.contains(assetID) {
            excludedAssetIDs.append(assetID)
        }
        if let petID = petID {
            recount(petID: petID)
        }
        save()
    }

    /// 撤销排除，让这张影像下次扫描时可以重新参与归类
    func restoreMedia(assetID: String) {
        excludedAssetIDs.removeAll { $0 == assetID }
        save()
    }

    /// 把一张影像改放到另一只宠物名下（识别错了的手动纠正）
    func moveMedia(assetID: String, to petID: UUID) {
        guard let index = mediaItems.firstIndex(where: { $0.id == assetID }),
              pets.contains(where: { $0.id == petID }) else { return }
        let oldPetID = mediaItems[index].petID
        mediaItems[index].petID = petID
        if let oldPetID, oldPetID != petID {
            recount(petID: oldPetID)
        }
        recount(petID: petID)
        // 手动改过的归属，重扫时要保留，否则又被聚回去
        if !pinnedAssetIDs.contains(assetID) {
            pinnedAssetIDs.append(assetID)
        }
        save()
    }

    /// 把 sourceID 整只并进 targetID（同一只被拆成两只时的兜底）
    func merge(petID sourceID: UUID, into targetID: UUID) {
        guard sourceID != targetID,
              let sourceIndex = pets.firstIndex(where: { $0.id == sourceID }),
              let targetIndex = pets.firstIndex(where: { $0.id == targetID }) else { return }

        let source = pets[sourceIndex]
        let movedIDs = mediaItems.filter { $0.petID == sourceID }.map(\.id)
        for i in mediaItems.indices where mediaItems[i].petID == sourceID {
            mediaItems[i].petID = targetID
        }
        for id in movedIDs where !pinnedAssetIDs.contains(id) {
            pinnedAssetIDs.append(id)
        }

        // 保留用户填过的信息：目标没名字来源、没生日、没备注时从来源补
        if !pets[targetIndex].isUserNamed, source.isUserNamed {
            pets[targetIndex].name = source.name
            pets[targetIndex].isUserNamed = true
        }
        if pets[targetIndex].birthday == nil { pets[targetIndex].birthday = source.birthday }
        if pets[targetIndex].note.isEmpty { pets[targetIndex].note = source.note }
        if source.isFavorite { pets[targetIndex].isFavorite = true }

        recount(petID: targetID)
        pets.removeAll { $0.id == sourceID }
        save()
    }

    private func recount(petID: UUID) {
        let items = mediaItems.filter { $0.petID == petID }
        guard let index = pets.firstIndex(where: { $0.id == petID }) else { return }
        if items.isEmpty {
            pets.remove(at: index)
            return
        }
        pets[index].photoCount = items.filter { $0.kind == .photo }.count
        pets[index].videoCount = items.filter { $0.kind == .video }.count
        pets[index].firstSeen = items.map(\.creationDate).min() ?? pets[index].firstSeen
        pets[index].lastSeen = items.map(\.creationDate).max() ?? pets[index].lastSeen
        if pets[index].coverAssetID == nil {
            pets[index].coverAssetID = items.first?.id
        }
    }

    func clearResults() {
        pets = []
        mediaItems = []
        lastScanDate = nil
        phase = .idle
        save()
    }

    func markOnboardingSeen() {
        hasSeenOnboarding = true
        saveSettings()
    }

    // MARK: - 收藏 / 生日 / 备注

    func toggleFavorite(assetID: String) {
        guard let index = mediaItems.firstIndex(where: { $0.id == assetID }) else { return }
        mediaItems[index].isFavorite.toggle()
        save()
    }

    func toggleFavorite(petID: UUID) {
        guard let index = pets.firstIndex(where: { $0.id == petID }) else { return }
        pets[index].isFavorite.toggle()
        save()
    }

    func setBirthday(petID: UUID, birthday: Date?) {
        guard let index = pets.firstIndex(where: { $0.id == petID }) else { return }
        pets[index].birthday = birthday
        save()
    }

    func setNote(petID: UUID, note: String) {
        guard let index = pets.firstIndex(where: { $0.id == petID }) else { return }
        pets[index].note = note
        save()
    }

    /// 收藏的影像（跨宠物）
    var favoriteMedia: [MediaItem] {
        mediaItems.filter(\.isFavorite).sorted { $0.creationDate > $1.creationDate }
    }

    var totalMediaCount: Int { mediaItems.count }

    // MARK: - 统计

    func statistics(for petID: UUID) -> PetStatistics {
        let items = media(for: petID)
        var stats = PetStatistics()
        stats.photoCount = items.filter { $0.kind == .photo }.count
        stats.videoCount = items.filter { $0.kind == .video }.count
        // media(for:) 不保证有序，跨度和「拍得最多的月份」都不能依赖 first/last
        guard let earliest = items.map(\.creationDate).min(),
              let latest = items.map(\.creationDate).max() else { return stats }

        stats.spanDays = Calendar.current.dateComponents([.day], from: earliest, to: latest).day ?? 0

        let calendar = Calendar.current
        var buckets: [String: Int] = [:]
        var dates: [String: Date] = [:]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM"

        for item in items {
            let key = formatter.string(from: item.creationDate)
            buckets[key, default: 0] += 1
            if dates[key] == nil {
                let comps = calendar.dateComponents([.year, .month], from: item.creationDate)
                dates[key] = calendar.date(from: comps) ?? item.creationDate
            }
        }

        let ordered = buckets.keys.sorted()
        stats.monthlyCounts = ordered.map { key in
            MonthBucket(id: key, date: dates[key] ?? Date(), count: buckets[key] ?? 0)
        }
        stats.busiestMonth = stats.monthlyCounts.max { $0.count < $1.count }
        if !stats.monthlyCounts.isEmpty {
            stats.averagePerMonth = Double(items.count) / Double(stats.monthlyCounts.count)
        }
        return stats
    }

    /// 按年分组（详情页时间轴用）
    func groupedByYear(_ items: [MediaItem]) -> [MediaGroup] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年"

        var order: [String] = []
        var buckets: [String: [MediaItem]] = [:]
        for item in items {
            let key = formatter.string(from: item.creationDate)
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(item)
        }
        // 按年份正序排：时间轴要从最早长到最近，不能依赖插入顺序
        return order.sorted().map { key in
            MediaGroup(
                id: key,
                title: key,
                date: buckets[key]?.min(by: { $0.creationDate < $1.creationDate })?.creationDate ?? Date(),
                items: (buckets[key] ?? []).sorted { $0.creationDate < $1.creationDate }
            )
        }
    }

    /// 按天分组（升序，时间轴用）
    func groupedByDay(_ items: [MediaItem]) -> [MediaGroup] {
        let calendar = Calendar.current
        var order: [Date] = []
        var buckets: [Date: [MediaItem]] = [:]
        for item in items {
            let comps = calendar.dateComponents([.year, .month, .day], from: item.creationDate)
            let day = calendar.date(from: comps) ?? item.creationDate
            if buckets[day] == nil {
                buckets[day] = []
                order.append(day)
            }
            buckets[day]?.append(item)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return order.sorted().map { day in
            MediaGroup(
                id: "\(day.timeIntervalSince1970)",
                title: formatter.string(from: day),
                date: day,
                items: (buckets[day] ?? []).sorted { $0.creationDate < $1.creationDate }
            )
        }
    }

    // MARK: - 成长里程碑

    func milestones(for petID: UUID) -> [Milestone] {
        let items = media(for: petID)
        guard let first = items.first else { return [] }

        var result: [Milestone] = [
            Milestone(
                id: "first",
                kind: .firstAppearance,
                date: first.creationDate,
                assetID: first.id,
                title: "第一次出现",
                subtitle: formatDate(first.creationDate)
            )
        ]

        let calendar = Calendar.current
        let firstDate = first.creationDate

        for year in 1...10 {
            guard let anniversary = calendar.date(byAdding: .year, value: year, to: firstDate) else { continue }
            guard anniversary <= Date() else { break }
            guard let closest = items.min(by: {
                abs($0.creationDate.timeIntervalSince(anniversary)) <
                abs($1.creationDate.timeIntervalSince(anniversary))
            }) else { continue }
            guard abs(closest.creationDate.timeIntervalSince(anniversary)) < 45 * 86400 else { continue }
            result.append(
                Milestone(
                    id: "year-\(year)",
                    kind: .anniversary(year),
                    date: closest.creationDate,
                    assetID: closest.id,
                    title: "第 \(year) 年",
                    subtitle: formatDate(closest.creationDate)
                )
            )
        }

        if let last = items.last, last.id != first.id {
            result.append(
                Milestone(
                    id: "latest",
                    kind: .latest,
                    date: last.creationDate,
                    assetID: last.id,
                    title: "最近的样子",
                    subtitle: formatDate(last.creationDate)
                )
            )
        }

        return result
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    // MARK: - 持久化

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        do {
            try encoder.encode(pets).write(to: petsFile, options: .atomic)
            try encoder.encode(mediaItems).write(to: mediaFile, options: .atomic)
            saveSettings()
        } catch {
            print("保存失败: \(error)")
        }
    }

    private func saveSettings() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let meta = Meta(
            lastScanDate: lastScanDate,
            distanceThreshold: distanceThreshold,
            maxDayGap: maxDayGap,
            hasSeenOnboarding: hasSeenOnboarding,
            excludedAssetIDs: excludedAssetIDs,
            pinnedAssetIDs: pinnedAssetIDs
        )
        if let data = try? encoder.encode(meta) {
            try? data.write(to: metaFile, options: .atomic)
        }
    }

    private func load() {
        isLoading = true
        defer { isLoading = false }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: petsFile),
           let decoded = try? decoder.decode([Pet].self, from: data) {
            pets = decoded
        }
        if let data = try? Data(contentsOf: mediaFile),
           let decoded = try? decoder.decode([MediaItem].self, from: data) {
            mediaItems = decoded
        }
        if let data = try? Data(contentsOf: metaFile),
           let meta = try? decoder.decode(Meta.self, from: data) {
            lastScanDate = meta.lastScanDate
            distanceThreshold = meta.distanceThreshold
            maxDayGap = meta.maxDayGap
            hasSeenOnboarding = meta.hasSeenOnboarding ?? false
            excludedAssetIDs = meta.excludedAssetIDs ?? []
            pinnedAssetIDs = meta.pinnedAssetIDs ?? []
        }
        if !pets.isEmpty {
            phase = .finished
        }
    }
}

/// 可跨线程传递的取消开关。
/// Task.detached 不继承父任务的取消状态，所以识别循环只能靠这个显式开关停下来。
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }

    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}