import Foundation
import Photos
import UIKit
import AVFoundation
import CoreGraphics

/// 相册访问与缩略图加载
final class PhotoLibraryService {

    static let shared = PhotoLibraryService()

    private let imageManager = PHCachingImageManager()
    private let thumbnailCache = NSCache<NSString, UIImage>()

    private init() {
        thumbnailCache.countLimit = 600
    }

    // MARK: - 权限

    func requestAuthorization() async -> PHAuthorizationStatus {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if current != .notDetermined { return current }
        return await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    func currentAuthorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    // MARK: - 抓取候选影像

    /// 拉取相册里所有照片和视频的元数据（此时还不知道有没有动物）
    func fetchAllMedia() -> [MediaItem] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        options.includeHiddenAssets = false

        let assets = PHAsset.fetchAssets(with: options)
        var items: [MediaItem] = []
        items.reserveCapacity(assets.count)

        assets.enumerateObjects { asset, _, _ in
            guard asset.mediaType == .image || asset.mediaType == .video else { return }
            let kind: MediaKind = asset.mediaType == .video ? .video : .photo
            // 跳过截图：几乎不可能有宠物，且数量往往很多，省识别时间
            if kind == .photo, asset.mediaSubtypes.contains(.photoScreenshot) { return }

            items.append(
                MediaItem(
                    id: asset.localIdentifier,
                    creationDate: asset.creationDate ?? Date(),
                    kind: kind,
                    species: .other,
                    confidence: 0,
                    pixelWidth: asset.pixelWidth,
                    pixelHeight: asset.pixelHeight,
                    duration: asset.duration,
                    petID: nil
                )
            )
        }

        return items
    }

    func asset(for identifier: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject
    }

    // MARK: - 取图（识别用）

    /// 同步取一张小图给 Vision 用。
    /// PHImageManager 对视频资源同样会返回封面帧，所以照片和视频走同一条路径。
    func requestAnalysisImage(for identifier: String, maxDimension: CGFloat = 448) -> CGImage? {
        guard let asset = asset(for: identifier) else { return nil }
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .fastFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        var result: CGImage?
        imageManager.requestImage(
            for: asset,
            targetSize: CGSize(width: maxDimension, height: maxDimension),
            contentMode: .aspectFit,
            options: options
        ) { image, _ in
            result = image?.cgImage
        }
        return result
    }

    // MARK: - 缩略图（UI 用，带缓存）

    func thumbnail(for identifier: String, size: CGSize) -> UIImage? {
        let key = "\(identifier)-\(Int(size.width))x\(Int(size.height))" as NSString
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        guard let asset = asset(for: identifier) else { return nil }

        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        var image: UIImage?
        imageManager.requestImage(
            for: asset,
            targetSize: size,
            contentMode: .aspectFill,
            options: options
        ) { result, _ in
            image = result
        }
        if let image = image {
            thumbnailCache.setObject(image, forKey: key)
        }
        return image
    }

    /// 异步加载大图（详情页用）
    func loadFullImage(for identifier: String, targetSize: CGSize) async -> UIImage? {
        guard let asset = asset(for: identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .highQualityFormat
            options.resizeMode = .exact
            options.isNetworkAccessAllowed = true
            options.isSynchronous = false

            var didResume = false
            imageManager.requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                if isDegraded { return }
                guard !didResume else { return }
                didResume = true
                continuation.resume(returning: image)
            }
        }
    }

    /// 视频播放条目
    func requestPlayerItem(for identifier: String) async -> AVPlayerItem? {
        guard let asset = asset(for: identifier) else { return nil }
        return await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .automatic
            imageManager.requestPlayerItem(forVideo: asset, options: options) { item, _ in
                continuation.resume(returning: item)
            }
        }
    }

    /// 缩略图缓存预热
    func startCaching(identifiers: [String], size: CGSize) {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        var list: [PHAsset] = []
        assets.enumerateObjects { asset, _, _ in list.append(asset) }
        imageManager.startCachingImages(
            for: list,
            targetSize: size,
            contentMode: .aspectFill,
            options: nil
        )
    }
}
