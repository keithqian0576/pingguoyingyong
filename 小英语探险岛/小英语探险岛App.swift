import SwiftUI

@main
struct EnglishIslandApp: App {
    @StateObject private var store = Store.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
