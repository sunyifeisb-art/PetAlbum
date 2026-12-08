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
        let analyzed: [(item: MediaItem, print: [Float]?)] = await withTaskCancellationHandler {
            await Task.detached(priority: .userInitiated) { [weak self] in
                var output: [(MediaItem, [Float]?)] = []
                output.reserveCapacity(candidates.count)
                let library = PhotoLibraryService.shared

                for (index, candidate) in candidates.enumerated() {
                    if Task.isCancelled { return [] }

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
        } onCancel: {
            // 取消时 detached 任务靠 Task.isCancelled 自行退出
        }

        if Task.isCancelled {
            phase = .idle
            return
        }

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
            maxDayGap: maxDayGap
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
        }
        if !pets.isEmpty {
            phase = .finished
        }
    }
}
