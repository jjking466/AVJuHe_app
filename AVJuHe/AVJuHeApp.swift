import SwiftUI

@main
struct AVJuHeApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var settings = SettingsStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(settings)
                .tint(settings.themeColor)
        }
    }
}
