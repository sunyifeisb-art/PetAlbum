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
    @State private var dragOffset: CGFloat = 0
    @State private var isLeaving = false

    private var current: MediaItem? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    var body: some View {
        ZStack {
            Color.black
                .opacity(1 - min(abs(dragOffset) / 400, 0.6))
                .ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(items.indices, id: \.self) { offset in
                    MediaPage(
                        item: items[offset],
                        isActive: offset == index,
                        onSingleTap: { withAnimation(.easeInOut(duration: 0.2)) { showChrome.toggle() } }
                    )
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            .offset(y: dragOffset)
            .scaleEffect(1 - min(abs(dragOffset) / 2000, 0.12))

            if showChrome {
                topBar.transition(.opacity)
                bottomBar.transition(.opacity)
            }
        }
        .gesture(dismissGesture)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .statusBarHidden(!showChrome)
        .onAppear {
            index = items.firstIndex { $0.id == startID } ?? 0
        }
    }

    // MARK: - 下拉关闭

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                // 只接管明显向下的竖直拖动，横向留给翻页
                guard value.translation.height > 0,
                      value.translation.height > abs(value.translation.width) else { return }
                dragOffset = value.translation.height
            }
            .onEnded { value in
                if value.translation.height > 120 || value.predictedEndTranslation.height > 260 {
                    isLeaving = true
                    dismiss()
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                        dragOffset = 0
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
    let onSingleTap: () -> Void

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var zoom: CGFloat = 1
    @State private var gestureZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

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
                            .simultaneousGesture(drag)
                            .onTapGesture(count: 2) { toggleZoom() }
                            .onTapGesture(count: 1) { onSingleTap() }
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .task(id: item.id) {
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

    private func resetTransform() {
        zoom = 1
        gestureZoom = 1
        offset = .zero
        lastOffset = .zero
    }

    private func toggleZoom() {
        Haptics.tap()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            if zoom > 1 {
                resetTransform()
            } else {
                zoom = 2.4
            }
        }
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
                    if total <= 1.02 {
                        offset = .zero
                        lastOffset = .zero
                    }
                }
            }
    }

    private var drag: some Gesture {
        DragGesture()
            .onChanged { value in
                guard zoom > 1 else { return }
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                guard zoom > 1 else { return }
                lastOffset = offset
            }
    }
}
