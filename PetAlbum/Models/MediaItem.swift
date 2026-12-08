import Foundation
import CoreGraphics

/// 媒体类型
enum MediaKind: String, Codable, CaseIterable {
    case photo
    case video

    var displayName: String {
        switch self {
        case .photo: return "照片"
        case .video: return "视频"
        }
    }

    var symbolName: String {
        switch self {
        case .photo: return "photo"
        case .video: return "video"
        }
    }
}

/// 识别到的动物种类
enum AnimalSpecies: String, Codable, CaseIterable {
    case cat
    case dog
    case other

    var displayName: String {
        switch self {
        case .cat: return "猫"
        case .dog: return "狗"
        case .other: return "其他动物"
        }
    }

    var symbolName: String {
        switch self {
        case .cat: return "cat.fill"
        case .dog: return "dog.fill"
        case .other: return "pawprint.fill"
        }
    }

    /// Vision 分类器输出里与该物种相关的关键词
    var classifierKeywords: [String] {
        switch self {
        case .cat:
            return ["cat", "kitten", "feline", "tabby", "siamese", "persian cat"]
        case .dog:
            return ["dog", "puppy", "canine", "retriever", "terrier", "poodle",
                    "shepherd", "husky", "corgi", "beagle", "bulldog", "pug",
                    "chihuahua", "dachshund", "spaniel", "collie", "maltese"]
        case .other:
            return []
        }
    }
}

/// 相册里的一条宠物影像记录
struct MediaItem: Identifiable, Codable, Hashable {
    /// PHAsset.localIdentifier
    let id: String
    /// 拍摄 / 创建时间
    let creationDate: Date
    let kind: MediaKind
    var species: AnimalSpecies
    /// 动物识别的置信度（0...1）
    var confidence: Float
    let pixelWidth: Int
    let pixelHeight: Int
    /// 视频时长（秒），照片为 0
    let duration: Double
    /// 归属的宠物 ID（聚类或用户手动指定）
    var petID: UUID?
    /// 用户收藏
    var isFavorite: Bool

    init(
        id: String,
        creationDate: Date,
        kind: MediaKind,
        species: AnimalSpecies,
        confidence: Float,
        pixelWidth: Int,
        pixelHeight: Int,
        duration: Double,
        petID: UUID?,
        isFavorite: Bool = false
    ) {
        self.id = id
        self.creationDate = creationDate
        self.kind = kind
        self.species = species
        self.confidence = confidence
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.duration = duration
        self.petID = petID
        self.isFavorite = isFavorite
    }

    enum CodingKeys: String, CodingKey {
        case id, creationDate, kind, species, confidence
        case pixelWidth, pixelHeight, duration, petID, isFavorite
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        creationDate = try c.decode(Date.self, forKey: .creationDate)
        kind = try c.decodeIfPresent(MediaKind.self, forKey: .kind) ?? .photo
        species = try c.decodeIfPresent(AnimalSpecies.self, forKey: .species) ?? .other
        confidence = try c.decodeIfPresent(Float.self, forKey: .confidence) ?? 0
        pixelWidth = try c.decodeIfPresent(Int.self, forKey: .pixelWidth) ?? 0
        pixelHeight = try c.decodeIfPresent(Int.self, forKey: .pixelHeight) ?? 0
        duration = try c.decodeIfPresent(Double.self, forKey: .duration) ?? 0
        petID = try c.decodeIfPresent(UUID.self, forKey: .petID)
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
    }

    var aspectRatio: CGFloat {
        guard pixelHeight > 0 else { return 1 }
        return CGFloat(pixelWidth) / CGFloat(pixelHeight)
    }

    var isPortrait: Bool { pixelHeight > pixelWidth }

    var durationText: String? {
        guard kind == .video, duration > 0 else { return nil }
        let total = Int(duration.rounded())
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    var resolutionText: String {
        guard pixelWidth > 0, pixelHeight > 0 else { return "" }
        return "\(pixelWidth) × \(pixelHeight)"
    }
}
