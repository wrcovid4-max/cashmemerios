import SwiftUI

@main
struct CashMemerWatchApp: App {
    @StateObject private var session = WatchSessionService.shared
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environmentObject(session)
                .environmentObject(settings)
                .appLanguage(settings.language)
                .tint(Theme.brand)
        }
    }
}

/// Two pages, swipeable via the page dots: History and Rates. All
/// read-only — creating a memo needs a keyboard and a signature, which belong on
/// the phone.
struct WatchRootView: View {
    var body: some View {
        TabView {
            WatchHistoryView()
            WatchRatesView()
        }
        .tabViewStyle(.page)
        .splashScreen(duration: 1.1)
    }
}
