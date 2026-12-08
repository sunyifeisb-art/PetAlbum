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
    /// 用户录入的生日，用来算真实年龄
    var birthday: Date?
    /// 备注
    var note: String
    /// 置顶收藏
    var isFavorite: Bool

    init(
        id: UUID = UUID(),
        name: String,
        species: AnimalSpecies,
        coverAssetID: String? = nil,
        firstSeen: Date,
        lastSeen: Date,
        photoCount: Int = 0,
        videoCount: Int = 0,
        isUserNamed: Bool = false,
        birthday: Date? = nil,
        note: String = "",
        isFavorite: Bool = false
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
        self.birthday = birthday
        self.note = note
        self.isFavorite = isFavorite
    }

    // 老版本存档没有新字段，解码时给默认值
    enum CodingKeys: String, CodingKey {
        case id, name, species, coverAssetID, firstSeen, lastSeen
        case photoCount, videoCount, isUserNamed, birthday, note, isFavorite
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        species = try c.decodeIfPresent(AnimalSpecies.self, forKey: .species) ?? .other
        coverAssetID = try c.decodeIfPresent(String.self, forKey: .coverAssetID)
        firstSeen = try c.decode(Date.self, forKey: .firstSeen)
        lastSeen = try c.decode(Date.self, forKey: .lastSeen)
        photoCount = try c.decodeIfPresent(Int.self, forKey: .photoCount) ?? 0
        videoCount = try c.decodeIfPresent(Int.self, forKey: .videoCount) ?? 0
        isUserNamed = try c.decodeIfPresent(Bool.self, forKey: .isUserNamed) ?? false
        birthday = try c.decodeIfPresent(Date.self, forKey: .birthday)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }

    /// 记录跨度（天）
    var spanDays: Int {
        Calendar.current.dateComponents([.day], from: firstSeen, to: lastSeen).day ?? 0
    }

    var totalCount: Int { photoCount + videoCount }

    /// 有生日就用生日算，没有就用相册记录跨度
    var ageDescription: String {
        if let birthday, let text = Pet.ageText(from: birthday, to: lastSeen) {
            return text
        }
        return spanDescription
    }

    var spanDescription: String {
        if spanDays < 1 { return "同一天" }
        if spanDays < 60 { return "\(spanDays) 天" }
        let months = spanDays / 30
        if months < 24 { return "\(months) 个月" }
        return String(format: "%.1f 年", Double(spanDays) / 365.0)
    }

    /// 距离今天多少天没新照片
    var daysSinceLastSeen: Int {
        Calendar.current.dateComponents([.day], from: lastSeen, to: Date()).day ?? 0
    }

    static func ageText(from birthday: Date, to date: Date) -> String? {
        guard birthday <= date else { return nil }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: birthday, to: date)
        let years = c.year ?? 0
        let months = c.month ?? 0
        let days = c.day ?? 0
        if years >= 1 {
            if months > 0 { return "\(years) 岁 \(months) 个月" }
            return "\(years) 岁"
        }
        if months >= 1 {
            return days > 0 ? "\(months) 个月 \(days) 天" : "\(months) 个月"
        }
        return "\(days) 天"
    }
}

/// 成长里程碑
struct Milestone: Identifiable, Hashable {
    enum Kind: Hashable {
        case firstAppearance
        case anniversary(Int)
        case latest
    }

    let id: String
    let kind: Kind
    let date: Date
    let assetID: String
    let title: String
    let subtitle: String

    var symbol: String {
        switch kind {
        case .firstAppearance: return "sparkles"
        case .anniversary: return "birthday.cake.fill"
        case .latest: return "clock.fill"
        }
    }
}

/// 单只宠物的统计摘要
struct PetStatistics {
    var photoCount: Int = 0
    var videoCount: Int = 0
    var spanDays: Int = 0
    var monthlyCounts: [MonthBucket] = []
    var busiestMonth: MonthBucket?
    var averagePerMonth: Double = 0

    var totalCount: Int { photoCount + videoCount }
}

/// 分组容器（年 / 天）
struct MediaGroup: Identifiable, Hashable {
    let id: String
    let title: String
    let date: Date
    let items: [MediaItem]
}

struct MonthBucket: Identifiable, Hashable {
    let id: String
    let date: Date
    let count: Int

    var label: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月"
        return f.string(from: date)
    }
}