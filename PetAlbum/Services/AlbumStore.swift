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

    /// 识别灵敏度（特征距离阈值），越小越严格
    @Published var distanceThreshold: Float = PetClusterer.defaultDistanceThreshold {
        didSet { saveSettings() }
    }
    /// 两次出现之间允许的最大间隔天数
    @Published var maxDayGap: Int = PetClusterer.defaultMaxDayGap {
        didSet { saveSettings() }
    }

    private let library = PhotoLibraryService.shared
    private var scanTask: Task<Void, Never>?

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
    }

    init() {
        load()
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
        scanTask?.cancel()
        scanTask = Task { [weak self] in
            await self?.performScan()
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        phase = .idle
    }

    private func performScan() async {
        phase = .requestingPermission

        let status = await library.requestAuthorization()
        guard status == .authorized || status == .limited else {
            phase = .failed("没有相册访问权限，请到「设置 → 隐私与安全性 → 照片」中开启")
            return
        }

        let candidates = library.fetchAllMedia()
        phase = .listingAssets(candidates.count)

        guard !candidates.isEmpty else {
            phase = .finished
            return
        }

        let total = candidates.count
        let threshold = distanceThreshold
        let gap = maxDayGap

        // 识别放到后台线程，主线程只负责刷新进度
        let analyzed: [(item: MediaItem, print: [Float]?)] = await Task.detached(priority: .userInitiated) { [weak self] in
            var output: [(MediaItem, [Float]?)] = []
            output.reserveCapacity(candidates.count)
            let library = PhotoLibraryService.shared

            for (index, candidate) in candidates.enumerated() {
                // 取消时保留已识别的部分，不白扫
                if Task.isCancelled { break }

                if let cgImage = library.requestAnalysisImage(for: candidate.id),
                   let result = AnimalDetector.detect(in: cgImage) {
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
            return output
        }.value

        phase = .clustering

        guard !analyzed.isEmpty else {
            mediaItems = []
            pets = []
            lastScanDate = Date()
            phase = .finished
            save()
            return
        }

        let items = analyzed.map { $0.item }
        let prints = analyzed.map { $0.print }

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

        apply(assignments: assignments, detected: items)
    }

    /// 后台线程回调进度（切回主线程）
    private func updateProgress(done: Int, total: Int) async {
        phase = .analyzing(done: done, total: total)
    }

    private func apply(assignments: [Int], detected: [MediaItem]) {
        var petByCluster: [Int: Pet] = [:]
        var updated = detected

        for (index, clusterID) in assignments.enumerated() where clusterID >= 0 {
            var item = updated[index]

            if var pet = petByCluster[clusterID] {
                if item.creationDate < pet.firstSeen {
                    pet.firstSeen = item.creationDate
                    pet.coverAssetID = item.id
                }
                if item.creationDate > pet.lastSeen {
                    pet.lastSeen = item.creationDate
                }
                if item.kind == .photo {
                    pet.photoCount += 1
                } else {
                    pet.videoCount += 1
                }
                item.petID = pet.id
                petByCluster[clusterID] = pet
            } else {
                let pet = Pet(
                    name: defaultName(for: item.species, existing: petByCluster.count),
                    species: item.species,
                    coverAssetID: item.id,
                    firstSeen: item.creationDate,
                    lastSeen: item.creationDate,
                    photoCount: item.kind == .photo ? 1 : 0,
                    videoCount: item.kind == .video ? 1 : 0
                )
                item.petID = pet.id
                petByCluster[clusterID] = pet
            }
            updated[index] = item
        }

        var newPets = Array(petByCluster.values)

        // 用户改过的名字要保留
        for index in newPets.indices {
            if let old = pets.first(where: {
                $0.species == newPets[index].species && $0.isUserNamed
            }) {
                newPets[index].name = old.name
                newPets[index].isUserNamed = true
            }
        }

        newPets.sort { $0.totalCount > $1.totalCount }

        mediaItems = updated.filter { $0.petID != nil }
        pets = newPets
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
    func removeMedia(assetID: String) {
        guard let index = mediaItems.firstIndex(where: { $0.id == assetID }) else { return }
        let petID = mediaItems[index].petID
        mediaItems.remove(at: index)
        if let petID = petID {
            recount(petID: petID)
        }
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
        guard let first = items.first, let last = items.last else { return stats }

        stats.spanDays = Calendar.current.dateComponents([.day], from: first.creationDate, to: last.creationDate).day ?? 0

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
        return order.map { key in
            MediaGroup(id: key, title: key, date: buckets[key]?.first?.creationDate ?? Date(), items: buckets[key] ?? [])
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
                items: buckets[day] ?? []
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
            hasSeenOnboarding: hasSeenOnboarding
        )
        if let data = try? encoder.encode(meta) {
            try? data.write(to: metaFile, options: .atomic)
        }
    }

    private func load() {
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
        }
        if !pets.isEmpty {
            phase = .finished
        }
    }
}