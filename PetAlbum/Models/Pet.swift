import Foundation

/// 一只被聚类识别出来的宠物
struct Pet: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var species: AnimalSpecies
    /// 封面使用的 asset id
    var coverAssetID: String?
    /// 该宠物最早出现的日期
    var firstSeen: Date
    /// 该宠物最近一次出现的日期
    var lastSeen: Date
    var photoCount: Int
    var videoCount: Int
    /// 用户是否手动改过名字（改过就不再被自动命名覆盖）
    var isUserNamed: Bool

    init(
        id: UUID = UUID(),
        name: String,
        species: AnimalSpecies,
        coverAssetID: String? = nil,
        firstSeen: Date,
        lastSeen: Date,
        photoCount: Int = 0,
        videoCount: Int = 0,
        isUserNamed: Bool = false
    ) {
        self.id = id
        self.name = name
        self.species = species
        self.coverAssetID = coverAssetID
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.photoCount = photoCount
        self.videoCount = videoCount
        self.isUserNamed = isUserNamed
    }

    /// 记录跨度（天）
    var spanDays: Int {
        Calendar.current.dateComponents([.day], from: firstSeen, to: lastSeen).day ?? 0
    }

    var totalCount: Int { photoCount + videoCount }

    /// 首次出现时的年龄描述占位（真正年龄需要用户录入生日）
    var spanDescription: String {
        if spanDays < 1 { return "同一天" }
        if spanDays < 60 { return "\(spanDays) 天" }
        let months = spanDays / 30
        if months < 24 { return "\(months) 个月" }
        return String(format: "%.1f 年", Double(spanDays) / 365.0)
    }
}

/// 成长里程碑
struct Milestone: Identifiable {
    enum Kind {
        case firstAppearance
        case firstYear
        case anniversary(Int)
        case latest
    }

    let id: String
    let kind: Kind
    let date: Date
    let assetID: String
    let title: String
    let subtitle: String
}
