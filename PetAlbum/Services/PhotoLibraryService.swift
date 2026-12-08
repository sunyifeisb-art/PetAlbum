import Foundation
import Photos
import UIKit
import AVFoundation
import CoreGraphics

/// 相册访问与缩略图加载
final class PhotoLibraryService: NSObject {

    static let shared = PhotoLibraryService()

    /// 相册内容发生变化（新拍了照片、删了照片、改了收藏）
    var onChange: (() -> Void)?

    private var isObserving = false

    private let imageManager = PHCachingImageManager()
    private let thumbnailCache = NSCache<NSString, UIImage>()
    /// PHAsset 查询是同步且昂贵的操作，按 identifier 缓存，避免每张图都重新 fetch
    private let assetCache = NSCache<NSString, PHAsset>()
    /// 全量 asset 索引，扫描时一次性建好，后续 O(1) 命中
    private var assetIndex: [String: PHAsset] = [:]
    private let indexLock = NSLock()

    private override init() {
        super.init()
        thumbnailCache.countLimit = 600
        assetCache.countLimit = 4000
    }

    // MARK: - 变更监听

    /// 开始监听相册变化。新拍的照片不会再被漏掉。
    func startObservingChanges() {
        guard !isObserving else { return }
        isObserving = true
        PHPhotoLibrary.shared().register(self)
    }

    func stopObservingChanges() {
        guard isObserving else { return }
        isObserving = false
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    /// 受限访问时，让用户追加授权的照片。
    /// 这个接口在不同 SDK 里的 Swift 名不完全一致，用 selector 调用避开版本差异。
    func presentLimitedPicker(from controller: UIViewController?) {
        guard let controller else { return }
        let selector = NSSelectorFromString("presentLimitedLibraryPickerFromViewController:")
        let target = PHPhotoLibrary.shared()
        guard target.responds(to: selector) else { return }
        _ = target.perform(selector, with: controller)
    }

    func isLimited() -> Bool {
        PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited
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
        if let cached = assetCache.object(forKey: identifier as NSString) {
            return cached
        }
        indexLock.lock()
        let indexed = assetIndex[identifier]
        indexLock.unlock()
        if let indexed {
            assetCache.setObject(indexed, forKey: identifier as NSString)
            return indexed
        }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else {
            return nil
        }
        assetCache.setObject(asset, forKey: identifier as NSString)
        return asset
    }

    /// 一次性把所有 asset 放进索引，扫描阶段省掉成千上万次同步查询
    func buildIndex() {
        let assets = PHAsset.fetchAssets(with: nil)
        var map: [String: PHAsset] = [:]
        map.reserveCapacity(assets.count)
        assets.enumerateObjects { asset, _, _ in
            map[asset.localIdentifier] = asset
        }
        indexLock.lock()
        assetIndex = map
        indexLock.unlock()
        assetCache.removeAllObjects()
    }

    /// 释放索引，扫描结束后调用，回收内存
    func releaseIndex() {
        indexLock.lock()
        assetIndex = [:]
        indexLock.unlock()
        assetCache.removeAllObjects()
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
        // 识别阶段只读本机已有的数据。开了「优化存储」时若允许联网，
        // 每张图都要等 iCloud 下载，几千张会把扫描拖成几小时。
        // 拿不到就跳过这一张，总比整个扫描卡住好。
        options.isNetworkAccessAllowed = false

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

// MARK: - 相册变化

extension PhotoLibraryService: PHPhotoLibraryChangeObserver {
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        // 索引和缩略图都可能过期，直接丢弃重来
        releaseIndex()
        thumbnailCache.removeAllObjects()
        assetCache.removeAllObjects()
        DispatchQueue.main.async { [weak self] in
            self?.onChange?()
        }
    }
}
