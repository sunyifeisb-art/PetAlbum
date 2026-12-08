import SwiftUI
import AVKit

/// 单张影像详情
struct MediaDetailView: View {
    @EnvironmentObject private var store: AlbumStore
    let item: MediaItem

    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var showRemoveConfirm = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()

                if item.kind == .video, let player = player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea(edges: .bottom)
                } else if let image = image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        showRemoveConfirm = true
                    } label: {
                        Label("从这只宠物中移除", systemImage: "minus.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.white)
                }
            }
        }
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarBackground(Color.black, for: .navigationBar)
        .preferredColorScheme(.dark)
        .confirmationDialog(
            "把这张影像从「\(petName)」中移除？",
            isPresented: $showRemoveConfirm,
            titleVisibility: .visible
        ) {
            Button("移除", role: .destructive) {
                store.removeMedia(assetID: item.id)
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("照片本身不会从系统相册删除。")
        }
        .task {
            if item.kind == .video {
                player = await PhotoLibraryService.shared
                    .requestPlayerItem(for: item.id)
                    .map { AVPlayer(playerItem: $0) }
                player?.play()
            } else {
                image = await PhotoLibraryService.shared.loadFullImage(
                    for: item.id,
                    targetSize: CGSize(width: 2048, height: 2048)
                )
            }
        }
        .onDisappear {
            player?.pause()
        }
    }

    private var petName: String {
        guard let petID = item.petID, let pet = store.pet(with: petID) else {
            return "宠物"
        }
        return pet.name
    }

    private var title: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: item.creationDate)
    }
}
