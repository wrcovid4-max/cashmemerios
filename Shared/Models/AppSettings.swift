import LanguageKit
import Combine
import Foundation

/// App-wide preferences, backed by the App Group `UserDefaults` so the widget
/// extension and Live Activity read the same language and currency as the app.
///
/// `ObservableObject` rather than `@Observable` — Xcode 14.2 predates Observation.
final class AppSettings: ObservableObject {
    /// Shared container so the app, widget extension and watch read one set of
    /// preferences. Declared here rather than on the Core Data stack because the
    /// watch target does not link Core Data.
    static let appGroupID = "group.com.cashmemer.shared"

    private let defaults: UserDefaults

    @Published var language: AppLanguage { didSet { store(language.rawValue, .language) } }
    @Published var theme: AppTheme { didSet { store(theme.rawValue, .theme) } }
    @Published var massPrint: MassPrintOption { didSet { store(massPrint.rawValue, .massPrint) } }
    @Published var priceUnit: PriceUnit { didSet { store(priceUnit.rawValue, .priceUnit) } }
    @Published var showPage1: Bool { didSet { store(showPage1, .showPage1) } }
    @Published var showPage2: Bool { didSet { store(showPage2, .showPage2) } }
    @Published var accent: AccentTheme { didSet { store(accent.rawValue, .accent); AccentPalette.current = accent } }
    @Published var defaultCurrencyCode: String { didSet { store(defaultCurrencyCode, .currency) } }
    @Published var appLockEnabled: Bool { didSet { store(appLockEnabled, .appLock) } }
    @Published var biometricsEnabled: Bool { didSet { store(biometricsEnabled, .biometrics) } }
    @Published var defaultSignaturePNG: Data? { didSet { store(defaultSignaturePNG, .signature) } }
    /// The signature currently drawn on the in-progress receipt, kept apart from
    /// `defaultSignaturePNG` so it survives leaving the tab or quitting the app
    /// without being promoted to the default for every future memo.
    @Published var draftSignaturePNG: Data? { didSet { store(draftSignaturePNG, .draftSignature) } }
    @Published var googleAccountEmail: String? { didSet { store(googleAccountEmail, .googleEmail) } }
    @Published var googleAccountName: String? { didSet { store(googleAccountName, .googleName) } }
    @Published var customCurrencies: [Currency] { didSet { storeJSON(customCurrencies, .customCurrencies) } }
    @Published var lastScanDate: Date? { didSet { store(lastScanDate, .lastScanDate) } }
    @Published var scansToday: Int { didSet { store(scansToday, .scansToday) } }
    /// Pre-filled Page 1 footer on every new receipt (Android: Prefilled footers).
    @Published var footerOneDefault: String { didSet { store(footerOneDefault, .footerOne) } }
    /// Pre-filled Page 2 footer on every new receipt.
    @Published var footerTwoDefault: String { didSet { store(footerTwoDefault, .footerTwo) } }
    /// When on, new receipts always use the Settings footer and it cannot be edited.
    @Published var lockFooterOne: Bool { didSet { store(lockFooterOne, .lockFooterOne) } }
    @Published var lockFooterTwo: Bool { didSet { store(lockFooterTwo, .lockFooterTwo) } }
    /// When on, the signature pad ignores touches so a signed memo cannot be marked by accident.
    @Published var lockSignature: Bool { didSet { store(lockSignature, .lockSignature) } }
    /// Prints each tax of a scanned receipt on its own memo line.
    @Published var showTaxBreakdown: Bool { didSet { store(showTaxBreakdown, .showTaxBreakdown) } }
    /// Adds fees read from a scanned receipt (delivery, packing) to the total.
    @Published var includeScanFees: Bool { didSet { store(includeScanFees, .includeScanFees) } }
    /// When off, bulk scanning pauses on mobile data and carries on once Wi-Fi is back.
    @Published var allowBulkOnCellular: Bool { didSet { store(allowBulkOnCellular, .allowBulkCellular) } }
    /// Spooky sound effects and background music. Off means silent.
    @Published var appSounds: Bool {
        didSet {
            store(appSounds, .appSounds)
        }
    }

    /// Daily automatic backup (Android: Automatic Backup). See `AutoBackupService`.
    @Published var autoBackup: Bool { didSet { store(autoBackup, .autoBackup) } }
    @Published var lastAutoBackup: Date? { didSet { store(lastAutoBackup, .lastAutoBackup) } }
    /// Display name of the backup folder the user chose; nil means the app's own Backups folder.
    @Published var autoBackupFolderName: String? { didSet { store(autoBackupFolderName, .autoBackupFolderName) } }
    /// Two-way receipt sync with the current Android app: receipts made or edited here are written to its
    /// cloud documents, and its newer edits come back. Off by default; see `AndroidCurrentSchema.swift`.
    @Published var syncWithAndroidApp: Bool { didSet { store(syncWithAndroidApp, .syncWithAndroidApp) } }
    /// Save a PDF of each receipt as soon as it is generated, including bulk scans (Android: Auto-download PDF).
    @Published var autoDownloadPDF: Bool { didSet { store(autoDownloadPDF, .autoDownloadPDF) } }
    /// Display name of the folder those PDFs go into; nil means the app's own Documents/Receipts.
    @Published var downloadFolderName: String? { didSet { store(downloadFolderName, .downloadFolderName) } }
    /// Print each receipt as soon as it is generated (Android: Auto-Print).
    @Published var autoPrint: Bool { didSet { store(autoPrint, .autoPrint) } }
    /// Offer to email or text each receipt to the customer as soon as it is generated (Android: Auto-Send).
    @Published var autoSend: Bool { didSet { store(autoSend, .autoSend) } }
    /// The printer chosen for Auto-Print; nil opens the system print dialog each time.
    @Published var autoPrinterURLString: String? { didSet { store(autoPrinterURLString, .autoPrinterURL) } }

    init(defaults: UserDefaults? = nil) {
        let store = defaults
            ?? UserDefaults(suiteName: AppSettings.appGroupID)
            ?? .standard
        self.defaults = store

        language = AppLanguage(rawValue: store.string(forKey: Keys.language.rawValue) ?? "") ?? .english
        theme = AppTheme(rawValue: store.string(forKey: Keys.theme.rawValue) ?? "") ?? .system
        massPrint = MassPrintOption(rawValue: store.string(forKey: Keys.massPrint.rawValue) ?? "") ?? .both
        priceUnit = PriceUnit(rawValue: store.string(forKey: Keys.priceUnit.rawValue) ?? "") ?? .piece
        showPage1 = store.object(forKey: Keys.showPage1.rawValue) as? Bool ?? true
        showPage2 = store.object(forKey: Keys.showPage2.rawValue) as? Bool ?? true
        accent = AccentTheme(rawValue: store.string(forKey: Keys.accent.rawValue) ?? "") ?? .green
        defaultCurrencyCode = store.string(forKey: Keys.currency.rawValue) ?? Currency.usd.code
        appLockEnabled = store.bool(forKey: Keys.appLock.rawValue)
        biometricsEnabled = store.bool(forKey: Keys.biometrics.rawValue)
        defaultSignaturePNG = store.data(forKey: Keys.signature.rawValue)
        draftSignaturePNG = store.data(forKey: Keys.draftSignature.rawValue)
        googleAccountEmail = store.string(forKey: Keys.googleEmail.rawValue)
        googleAccountName = store.string(forKey: Keys.googleName.rawValue)
        customCurrencies = Self.loadJSON([Currency].self, key: .customCurrencies, defaults: store) ?? []
        lastScanDate = store.object(forKey: Keys.lastScanDate.rawValue) as? Date
        scansToday = store.integer(forKey: Keys.scansToday.rawValue)
        footerOneDefault = store.string(forKey: Keys.footerOne.rawValue) ?? "Thank You for shopping !!!"
        footerTwoDefault = store.string(forKey: Keys.footerTwo.rawValue) ?? ""
        lockFooterOne = store.bool(forKey: Keys.lockFooterOne.rawValue)
        lockFooterTwo = store.bool(forKey: Keys.lockFooterTwo.rawValue)
        lockSignature = store.bool(forKey: Keys.lockSignature.rawValue)
        showTaxBreakdown = store.bool(forKey: Keys.showTaxBreakdown.rawValue)
        includeScanFees = store.object(forKey: Keys.includeScanFees.rawValue) as? Bool ?? true
        allowBulkOnCellular = store.object(forKey: Keys.allowBulkCellular.rawValue) as? Bool ?? true
        appSounds = store.object(forKey: Keys.appSounds.rawValue) as? Bool ?? true
        autoBackup = store.bool(forKey: Keys.autoBackup.rawValue)
        lastAutoBackup = store.object(forKey: Keys.lastAutoBackup.rawValue) as? Date
        autoBackupFolderName = store.string(forKey: Keys.autoBackupFolderName.rawValue)
        syncWithAndroidApp = store.bool(forKey: Keys.syncWithAndroidApp.rawValue)
        autoDownloadPDF = store.object(forKey: Keys.autoDownloadPDF.rawValue) as? Bool ?? true
        downloadFolderName = store.string(forKey: Keys.downloadFolderName.rawValue)
        autoPrint = store.bool(forKey: Keys.autoPrint.rawValue)
        autoSend = store.bool(forKey: Keys.autoSend.rawValue)
        autoPrinterURLString = store.string(forKey: Keys.autoPrinterURL.rawValue)

        AccentPalette.current = accent   // before any view reads Theme.brand

        // A counter labelled "Scans Today" must not carry over from yesterday.
        if let last = lastScanDate, !Calendar.current.isDateInToday(last) {
            scansToday = 0
        }
    }

    var isSignedIntoGoogle: Bool { googleAccountEmail != nil }

    /// Built-in currencies plus anything the user added in Settings.
    var availableCurrencies: [Currency] {
        var seen = Set<String>()
        return (Currency.builtIn + customCurrencies).filter { seen.insert($0.code).inserted }
    }

    var defaultCurrency: Currency {
        availableCurrencies.first { $0.code == defaultCurrencyCode } ?? .usd
    }

    /// Resets all local preferences and counters to the same defaults as a fresh install.
    func resetToDefaults() {
        language = .english
        theme = .system
        massPrint = .both
        priceUnit = .piece
        showPage1 = true
        showPage2 = true
        accent = .green
        defaultCurrencyCode = Currency.usd.code
        appLockEnabled = false
        biometricsEnabled = false
        defaultSignaturePNG = nil
        draftSignaturePNG = nil
        googleAccountEmail = nil
        googleAccountName = nil
        customCurrencies = []
        lastScanDate = nil
        scansToday = 0
        footerOneDefault = "Thank You for shopping !!!"
        footerTwoDefault = ""
        lockFooterOne = false
        lockFooterTwo = false
        lockSignature = false
        showTaxBreakdown = false
        includeScanFees = true
        allowBulkOnCellular = true
        appSounds = true
        autoBackup = false
        lastAutoBackup = nil
        autoBackupFolderName = nil
        syncWithAndroidApp = false
        autoDownloadPDF = true
        downloadFolderName = nil
        autoPrint = false
        autoSend = false
        autoPrinterURLString = nil
        settingsStamp = nil
    }

    func recordScan(now: Date = Date()) {
        if let last = lastScanDate, Calendar.current.isDateInToday(last) {
            scansToday += 1
        } else {
            scansToday = 1
        }
        lastScanDate = now
    }

    func text(_ key: L10n.Key) -> String {
        L10n.string(key, language: language)
    }

    // MARK: - Storage

    private enum Keys: String {
        case language = "settings.language"
        case theme = "settings.theme"
        case accent = "settings.accent"
        case massPrint = "settings.massPrint"
        case priceUnit = "settings.priceUnit"
        case showPage1 = "settings.showPage1"
        case showPage2 = "settings.showPage2"
        case currency = "settings.defaultCurrency"
        case appLock = "settings.appLock"
        case biometrics = "settings.biometrics"
        case signature = "settings.defaultSignature"
        case draftSignature = "settings.draftSignature"
        case googleEmail = "settings.googleEmail"
        case googleName = "settings.googleName"
        case customCurrencies = "settings.customCurrencies"
        case lastScanDate = "settings.lastScanDate"
        case scansToday = "settings.scansToday"
        case footerOne = "settings.footerOne"
        case footerTwo = "settings.footerTwo"
        case lockFooterOne = "settings.lockFooterOne"
        case lockFooterTwo = "settings.lockFooterTwo"
        case lockSignature = "settings.lockSignature"
        case showTaxBreakdown = "settings.showTaxBreakdown"
        case includeScanFees = "settings.includeScanFees"
        case allowBulkCellular = "settings.allowBulkCellular"
        case appSounds = "settings.appSounds"
        case autoBackup = "settings.autoBackup"
        case lastAutoBackup = "settings.lastAutoBackup"
        case autoBackupFolderName = "settings.autoBackupFolderName"
        case autoPrint = "settings.autoPrint"
        case autoDownloadPDF = "settings.autoDownloadPDF"
        case syncWithAndroidApp = "settings.syncWithAndroidApp"
        case downloadFolderName = "settings.downloadFolderName"
        case autoSend = "settings.autoSend"
        case autoPrinterURL = "settings.autoPrinterURL"
        case settingsStamp = "settings.syncStamp"
    }

    /// When the synced preferences last changed, local or remote.
    ///
    /// Deliberately not `@Published`: writing it must not itself register as a
    /// settings change, or saving the stamp would trigger another push, which
    /// would write a new stamp, and so on.
    var settingsStamp: Date? {
        get { defaults.object(forKey: Keys.settingsStamp.rawValue) as? Date }
        set { defaults.set(newValue, forKey: Keys.settingsStamp.rawValue) }
    }

    private func store(_ value: Any?, _ key: Keys) {
        defaults.set(value, forKey: key.rawValue)
    }

    private func storeJSON<T: Encodable>(_ value: T, _ key: Keys) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key.rawValue)
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, key: Keys, defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key.rawValue) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
