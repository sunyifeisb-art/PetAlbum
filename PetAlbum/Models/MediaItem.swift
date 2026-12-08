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
    let species: AnimalSpecies
    /// 动物识别的置信度（0...1）
    let confidence: Float
    let pixelWidth: Int
    let pixelHeight: Int
    /// 视频时长（秒），照片为 0
    let duration: Double
    /// 归属的宠物 ID（聚类或用户手动指定）
    var petID: UUID?

    var aspectRatio: CGFloat {
        guard pixelHeight > 0 else { return 1 }
        return CGFloat(pixelWidth) / CGFloat(pixelHeight)
    }

    var isPortrait: Bool { pixelHeight > pixelWidth }
}
