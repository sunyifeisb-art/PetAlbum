import SwiftUI
import AVKit
import UIKit

/// 全屏看图 / 看视频，支持左右滑动、缩放、收藏
struct MediaDetailView: View {
    @EnvironmentObject private var store: AlbumStore
    let items: [MediaItem]
    let startID: String

    @State private var index: Int = 0
    @State private var showChrome = true

    private var current: MediaItem? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            TabView(selection: $index) {
                ForEach(items.indices, id: \.self) { offset in
                    MediaPage(item: items[offset], isActive: offset == index)
                        .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()

            if showChrome {
                chrome.transition(.opacity)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(showChrome ? .visible : .hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    Haptics.tap()
                    dismissSelf()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let current {
                    Button {
                        store.toggleFavorite(assetID: current.id)
                    } label: {
                        Image(systemName: current.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(current.isFavorite ? Theme.accent : .white)
                    }
                }
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .statusBarHidden(!showChrome)
        .onAppear {
            index = items.firstIndex { $0.id == startID } ?? 0
        }
    }

    @Environment(\.dismiss) private var dismiss
    private func dismissSelf() { dismiss() }

    private var chrome: some View {
        VStack {
            Spacer()
            if let current {
                VStack(spacing: 6) {
                    if let duration = current.durationText {
                        Text("视频 · \(duration)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    Text(dateText(current.creationDate))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("\(current.resolutionText) · \(current.species.displayName)")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .glassSurface(cornerRadius: 22)
                .padding(.bottom, 26)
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

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var zoom: CGFloat = 1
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
                            .scaleEffect(zoom)
                            .offset(offset)
                            .gesture(magnification.simultaneously(with: drag))
                            .onTapGesture(count: 2) {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    zoom = zoom > 1 ? 1 : 2.2
                                    if zoom == 1 { offset = .zero }
                                }
                            }
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .task(id: item.id) {
                if item.kind == .photo {
                    image = await PhotoLibraryService.shared.loadFullImage(
                        for: item.id,
                        targetSize: CGSize(width: proxy.size.width * 2, height: proxy.size.height * 2)
                    )
                } else {
                    player = await PhotoLibraryService.shared.requestPlayerItem(for: item.id).map { AVPlayer(playerItem: $0) }
                }
            }
        }
    }

    private var magnification: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                zoom = min(max(value.magnification, 1), 4)
            }
            .onEnded { _ in
                if zoom < 1.05 {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        zoom = 1
                        offset = .zero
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
                lastOffset = offset
            }
    }
}