import SwiftUI
import AVKit
import UIKit

/// 全屏看图 / 看视频：左右滑动、双指缩放、双击放大、下拉关闭、收藏与移出
struct MediaDetailView: View {
    @EnvironmentObject private var store: AlbumStore
    let items: [MediaItem]
    let startID: String

    @Environment(\.dismiss) private var dismiss

    @State private var index: Int = 0
    @State private var showChrome = true
    @State private var pageDrag: CGFloat = 0
    @State private var verticalDrag: CGFloat = 0
    @State private var axis: DragAxis?
    @State private var isZoomed = false
    @State private var pageWidth: CGFloat = 1

    private enum DragAxis { case horizontal, vertical }

    private var current: MediaItem? {
        items.indices.contains(index) ? items[index] : nil
    }

    var body: some View {
        GeometryReader { proxy in
            let w = max(proxy.size.width, 1)
            let h = max(proxy.size.height, 1)

            ZStack {
                Color.black
                    .opacity(1 - min(abs(verticalDrag) / 400, 0.6))
                    .ignoresSafeArea()

                // 只渲染当前页与左右各一页，避免上百张原图同时进内存
                HStack(spacing: 0) {
                    ForEach(items.indices, id: \.self) { i in
                        Group {
                            if abs(i - index) <= 1 {
                                MediaPage(
                                    item: items[i],
                                    isActive: i == index,
                                    onZoomChanged: { zoomed in
                                        if i == index { isZoomed = zoomed }
                                    },
                                    onSingleTap: {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            showChrome.toggle()
                                        }
                                    }
                                )
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: w, height: h)
                    }
                }
                .offset(x: -CGFloat(index) * w + pageDrag, y: verticalDrag)
                .scaleEffect(1 - min(abs(verticalDrag) / 2000, 0.12))

                if showChrome {
                    topBar.transition(.opacity)
                    bottomBar.transition(.opacity)
                }
            }
            .frame(width: w, height: h)
            .contentShape(Rectangle())
            .gesture(contentGesture)
            .onAppear {
                pageWidth = w
                if index == 0 {
                    index = items.firstIndex { $0.id == startID } ?? 0
                }
            }
            .onChange(of: w) { _, newValue in
                pageWidth = max(newValue, 1)
            }
        }
        .ignoresSafeArea()
        .background(Color.black)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden(!showChrome)
    }

    // MARK: - 横向翻页 / 下拉关闭（同一手势，先判方向）

    private var contentGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                guard !isZoomed else { return }

                if axis == nil {
                    axis = abs(value.translation.width) > abs(value.translation.height)
                        ? .horizontal
                        : .vertical
                }

                switch axis {
                case .horizontal:
                    var dx = value.translation.width
                    // 首尾页加阻尼，明确告诉手指已经到头
                    if (index == 0 && dx > 0) || (index >= items.count - 1 && dx < 0) {
                        dx *= 0.32
                    }
                    pageDrag = dx
                case .vertical:
                    if value.translation.height > 0 {
                        verticalDrag = value.translation.height
                    }
                case .none:
                    break
                }
            }
            .onEnded { value in
                defer { axis = nil }
                guard !isZoomed else { return }

                switch axis {
                case .horizontal:
                    let dx = value.translation.width
                    let predicted = value.predictedEndTranslation.width
                    let threshold = pageWidth * 0.22
                    var target = index
                    if (dx < -threshold || predicted < -pageWidth * 0.5), index < items.count - 1 {
                        target += 1
                    } else if (dx > threshold || predicted > pageWidth * 0.5), index > 0 {
                        target -= 1
                    }
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        index = target
                        pageDrag = 0
                    }
                case .vertical:
                    if value.translation.height > 120
                        || value.predictedEndTranslation.height > 260 {
                        Haptics.tap()
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                            verticalDrag = 0
                        }
                    }
                case .none:
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        pageDrag = 0
                        verticalDrag = 0
                    }
                }
            }
    }

    // MARK: - 顶栏

    private var topBar: some View {
        VStack {
            HStack {
                Button {
                    Haptics.tap()
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .glassSurface(cornerRadius: 19)
                }

                Spacer()

                if let current {
                    HStack(spacing: 10) {
                        Button {
                            Haptics.tap()
                            store.toggleFavorite(assetID: current.id)
                        } label: {
                            Image(systemName: current.isFavorite ? "heart.fill" : "heart")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(current.isFavorite ? Theme.accent : .white)
                                .frame(width: 38, height: 38)
                                .glassSurface(cornerRadius: 19)
                        }

                        Menu {
                            if let petID = current.petID, let pet = store.pet(with: petID) {
                                Text("属于「\(pet.name)」")
                            }

                            if store.pets.count > 1 {
                                Menu {
                                    ForEach(store.pets) { pet in
                                        Button {
                                            Haptics.select()
                                            store.moveMedia(assetID: current.id, to: pet.id)
                                        } label: {
                                            if pet.id == current.petID {
                                                Label(pet.name, systemImage: "checkmark")
                                            } else {
                                                Text(pet.name)
                                            }
                                        }
                                    }
                                } label: {
                                    Label("改放到其他宠物", systemImage: "arrow.triangle.branch")
                                }
                            }

                            Button(role: .destructive) {
                                Haptics.warning()
                                store.removeMedia(assetID: current.id)
                                dismiss()
                            } label: {
                                Label("不放进这只宠物", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .glassSurface(cornerRadius: 19)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Spacer()
        }
    }

    // MARK: - 底栏

    private var bottomBar: some View {
        VStack {
            Spacer()
            if let current {
                VStack(spacing: 5) {
                    if let duration = current.durationText {
                        Text("视频 · \(duration)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    Text(dateText(current.creationDate))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(current.resolutionText) · \(current.species.displayName) · \(index + 1)/\(items.count)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 13)
                .glassSurface(cornerRadius: 22)
                .padding(.bottom, 24)
                .padding(.horizontal, 24)
            }
        }
        .allowsHitTesting(false)
    }

    private func dateText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 EEEE"
        return f.string(from: date)
    }
}

// MARK: - 单页

private struct MediaPage: View {
    let item: MediaItem
    let isActive: Bool
    var onZoomChanged: (Bool) -> Void
    let onSingleTap: () -> Void

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var zoom: CGFloat = 1
    @State private var gestureZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var containerSize: CGSize = .zero

    private var isZoomed: Bool { zoom > 1.02 }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if item.kind == .video {
                    if let player {
                        VideoPlayer(player: player)
                            .ignoresSafeArea()
                            .onAppear { if isActive { player.play() } }
                            .onDisappear { player.pause() }
                            .onChange(of: isActive) { _, active in
                                active ? player.play() : player.pause()
                            }
                    } else {
                        ProgressView().tint(.white)
                    }
                } else {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .scaleEffect(zoom * gestureZoom)
                            .offset(offset)
                            .gesture(magnification)
                            // 放大时由子视图接管拖动；未放大时它什么都不做，交给父视图翻页
                            .simultaneousGesture(panGesture)
                            .onTapGesture(count: 2) { toggleZoom() }
                            .onTapGesture(count: 1) { onSingleTap() }
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .task(id: item.id) {
                containerSize = proxy.size
                resetTransform()
                if item.kind == .photo {
                    image = await PhotoLibraryService.shared.loadFullImage(
                        for: item.id,
                        targetSize: CGSize(
                            width: proxy.size.width * 2.4,
                            height: proxy.size.height * 2.4
                        )
                    )
                } else {
                    player = await PhotoLibraryService.shared
                        .requestPlayerItem(for: item.id)
                        .map { AVPlayer(playerItem: $0) }
                }
            }
        }
    }

    // MARK: - 变换

    private func resetTransform() {
        zoom = 1
        gestureZoom = 1
        offset = .zero
        lastOffset = .zero
        onZoomChanged(false)
    }

    private func toggleZoom() {
        Haptics.tap()
        let willZoom = !isZoomed
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            if willZoom {
                zoom = 2.4
            } else {
                zoom = 1
                gestureZoom = 1
                offset = .zero
                lastOffset = .zero
            }
        }
        onZoomChanged(willZoom)
    }

    /// 把平移限制在放大后的画面范围内，避免把图拖出屏幕
    private func clamp(_ value: CGSize, scale: CGFloat) -> CGSize {
        let maxX = max((scale - 1) * containerSize.width / 2, 0)
        let maxY = max((scale - 1) * containerSize.height / 2, 0)
        return CGSize(
            width: min(max(value.width, -maxX), maxX),
            height: min(max(value.height, -maxY), maxY)
        )
    }

    private var magnification: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                gestureZoom = min(max(value.magnification, 0.6), 4)
            }
            .onEnded { _ in
                let total = min(max(zoom * gestureZoom, 1), 4)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    zoom = total
                    gestureZoom = 1
                    offset = total <= 1.02 ? .zero : clamp(offset, scale: total)
                    lastOffset = offset
                }
                onZoomChanged(total > 1.02)
            }
    }

    private var panGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                guard isZoomed else { return }
                offset = clamp(
                    CGSize(
                        width: lastOffset.width + value.translation.width,
                        height: lastOffset.height + value.translation.height
                    ),
                    scale: zoom
                )
            }
            .onEnded { _ in
                guard isZoomed else { return }
                lastOffset = offset
            }
    }
}
