import SwiftUI

@main
struct PetAlbumApp: App {
    @StateObject private var store = AlbumStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(nil)
        }
    }
}
