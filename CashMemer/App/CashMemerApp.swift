import CoreData
import CoreSpotlight
import FirebaseCore
import SwiftUI
import WidgetKit

@main
struct CashMemerApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var lock = AppLockService()
    @StateObject private var quickStats = QuickStatsService()
    @StateObject private var navigation = AppNavigation.shared
    @StateObject private var remoteFeatures = RemoteFeatureConfig.shared
    @State private var remoteConfigRevision = 0
    @Environment(\.scenePhase) private var scenePhase

    private let persistence = PersistenceController.shared

    init() {
        // Must run before any Firebase API is touched.
        FirebaseApp.configure()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .id(settings.accent)   // rebuild every screen when the theme colour changes
                .overlay(alignment: .top) { ToastBanner() }
                .environment(\.managedObjectContext, persistence.container.viewContext)
                .environmentObject(settings)
                .environmentObject(lock)
                .environmentObject(quickStats)
                .environmentObject(navigation)
                .environmentObject(remoteFeatures)
                .onReceive(remoteFeatures.$revision) { remoteConfigRevision = $0 }
                .accessibilityIdentifier("cashmemer-remote-config-\(remoteConfigRevision)")
                .appLanguage(settings.language)
                .preferredColorScheme(settings.theme.colorScheme)
                .tint(Theme.brand)
                .task {
                    remoteFeatures.start()
                    // Restoring the session starts Firestore sync on success.
                    GoogleAuthService.shared.restorePreviousSignIn(into: settings)
                    await quickStats.start(settings: settings)
                }
                .onAppear {
                    AppSounds.shared.setEnabled(settings.appSounds)
                }
                .onChange(of: settings.appSounds) { enabled in
                    AppSounds.shared.setEnabled(enabled)
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        AppSounds.shared.resumeMusic()
                    } else {
                        AppSounds.shared.pauseMusic()
                    }
                }
                .onOpenURL { url in
                    // Google's callback comes back on its own scheme.
                    if GoogleAuthService.shared.handle(url: url) { return }
                    navigation.handle(url: url)
                }
                .onContinueUserActivity(CSSearchableItemActionType) { navigation.handle(userActivity: $0) }
                .onContinueUserActivity(SpotlightIndex.activityType) { navigation.handle(userActivity: $0) }
                // Any save — from the UI, an App Intent or a restore — refreshes
                // the watch payload and the widget timeline.
                .onReceive(
                    NotificationCenter.default.publisher(
                        for: .NSManagedObjectContextDidSave,
                        object: persistence.container.viewContext
                    )
                ) { _ in
                    PhoneSessionService.shared.push(
                        context: persistence.container.viewContext,
                        settings: settings,
                        rates: quickStats.rates
                    )
                    WidgetCenter.shared.reloadAllTimelines()
                }
                .onAppear {
                    PhoneSessionService.shared.push(
                        context: persistence.container.viewContext,
                        settings: settings,
                        rates: quickStats.rates
                    )
                }
                // A rates refresh has to reach the watch too; receipts alone
                // would leave its Rates page on whatever it first received.
                .onReceive(quickStats.$rates.dropFirst()) { rates in
                    PhoneSessionService.shared.push(
                        context: persistence.container.viewContext,
                        settings: settings,
                        rates: rates
                    )
                }
        }
        .onChange(of: scenePhase) { phase in
            // Re-arm the lock as soon as the app leaves the foreground, so a
            // backgrounded app never comes back already unlocked.
            if phase != .active, settings.appLockEnabled {
                lock.lock()
            }
            // Daily automatic backup: take one when the app opens or closes, if a day has passed.
            if phase == .active || phase == .background {
                AutoBackupService.runIfDue(context: persistence.container.viewContext, settings: settings)
            }
        }
    }
}

extension AppTheme {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
