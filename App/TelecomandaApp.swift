import SwiftData
import SwiftUI

@main
struct TelecomandaApp: App {
    @State private var controller = TVController()

    var body: some Scene {
        WindowGroup {
            RemoteView()
                .environment(controller)
                .preferredColorScheme(.dark)
        }
        .modelContainer(for: SavedTV.self)
    }
}
