import SwiftUI
import UIKit

/// 异步缩略图：请求放到后台队列，带淡入
struct AsyncThumbnail: View {
    let assetID: String
    let targetSize: CGSize
    var contentMode: ContentMode = .fill
    var cornerRadius: CGFloat = 0
    var showsPlaceholderIcon: Bool = true

    @State private var image: UIImage?
    @State private var loadedID: String?
    @State private var didAppear = false

    /// 只有当前 assetID 对应的图才算数，否则会短暂显示上一张
    private var displayImage: UIImage? {
        loadedID == assetID ? image : nil
    }

    var body: some View {
        ZStack {
            if let displayImage {
                Image(uiImage: displayImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
                    .transition(.opacity)
            } else {
                Rectangle()
                    .fill(Theme.accentSoft)
                    .overlay {
                        if showsPlaceholderIcon {
                            Image(systemName: "photo")
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.accent.opacity(0.35))
                        }
                    }
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .opacity(didAppear ? 1 : 0)
        .onAppear { didAppear = true }
        .task(id: assetID) {
            if let cached = ThumbnailProvider.shared.cached(assetID: assetID, size: targetSize) {
                image = cached
                loadedID = assetID
                return
            }
            let loaded = await ThumbnailProvider.shared.load(assetID: assetID, size: targetSize)
            guard !Task.isCancelled else { return }
            image = loaded
            loadedID = assetID
        }
    }
}

/// 缩略图加载器：独立队列 + 内存缓存
actor ThumbnailProvider {
    static let shared = ThumbnailProvider()

    private let limit = 500

    private func key(_ assetID: String, _ size: CGSize) -> String {
        "\(assetID)|\(Int(size.width))x\(Int(size.height))"
    }

    nonisolated func cached(assetID: String, size: CGSize) -> UIImage? {
        CacheBox.shared.get(key: "\(assetID)|\(Int(size.width))x\(Int(size.height))")
    }

    func load(assetID: String, size: CGSize) async -> UIImage? {
        let cacheKey = key(assetID, size)
        if let hit = CacheBox.shared.get(key: cacheKey) { return hit }

        let image = await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = PhotoLibraryService.shared.thumbnail(for: assetID, size: size)
                continuation.resume(returning: result)
            }
        }
        if let image {
            CacheBox.shared.set(key: cacheKey, image: image, limit: limit)
        }
        return image
    }
}

/// 线程安全的简单 LRU 缓存
final class CacheBox: @unchecked Sendable {
    static let shared = CacheBox()

    private let lock = NSLock()
    private var storage: [String: UIImage] = [:]
    private var order: [String] = []

    func get(key: String) -> UIImage? {
        lock.lock()
        defer { lock.unlock() }
        guard let hit = storage[key] else { return nil }
        // 命中即提到队尾，否则热图会按插入顺序被先淘汰
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
            order.append(key)
        }
        return hit
    }

    func set(key: String, image: UIImage, limit: Int) {
        lock.lock()
        defer { lock.unlock() }
        if storage[key] == nil {
            order.append(key)
        }
        storage[key] = image
        while order.count > limit {
            let oldest = order.removeFirst()
            storage.removeValue(forKey: oldest)
        }
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        storage.removeAll()
        order.removeAll()
    }
}
