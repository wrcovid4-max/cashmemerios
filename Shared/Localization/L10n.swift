import LanguageKit
import Foundation
import SwiftUI

/// In-app localization.
///
/// The ENG ⇄ اردو toggle has to flip the whole UI *without* an app relaunch, which
/// rules out `NSLocalizedString` and the bundle-swap tricks around it. Strings live
/// in Swift dictionaries instead, so switching language is just a published change.
enum L10n {
    enum Key: String, CaseIterable {
        // Brand
        case appName, appTagline

        // Navigation
        case newReceipt, history, dashboard, scan, rates, settings, members, archive, more

        // New Receipt
        case aiReceiptScanner, gallery, camera, scanBarcode, viewScanHistory
        case receiptDetails, titleField, placeStoreName, address, locationAddressGPS
        case currency, category, paymentType, selectMember
        case customerName, customerPhone, customerEmail
        case addItems, itemName, quantity, price, unitPrice, total, item
        case discountAndTax, discountType, taxPercentOptional
        case notes, notesPageTwo, livePreview
        case digitalSignature, signatureCaptured, signatureHint, saveAsDefaultSignature
        case clearAndRedraw, clear, generate

        // Memo
        case cashMemo, receiptNo, date, time, method, customer, subtotal, grandTotal
        case discount, tax, cashGiven, changeAmount, note, savedLocation, gps
        case authorizedSignature, scanQRForDetails, thankYouForShopping

        // History / archive
        case searchReceipts, noReceiptsYet, noReceiptsHint, archived, unarchive, delete, share, duplicate, printReceipt
        case autoPrint, autoSend, automaticBackup, chooseBackupFolder, lastBackup, choosePrinter
        case autoDownloadPDF, autoDownloadPDFInfo, downloadLocation, chooseDownloadFolder
        case useDefaultDownloadFolder, pdfSavedTo, pdfsSavedTo, pdfSaveFailed
        case syncWithAndroid, syncWithAndroidInfo

        // Dashboard
        case periodToday, periodWeek, periodMonth, periodYear, periodCustom
        case invoices, topStore, thisMonth, avgReceipt, totalItems, topCategory
        case highestReceipt, lowestReceipt, uniqueStores, inventoryValue
        case revenueTrend, insights, notEnoughData, noDataForPeriod
        case liveExchangeRates, updatedAt, refresh

        // Quick overview (sidebar)
        case quickOverview, todaysSales, todaysRevenue, totalProducts, scansToday
        case online, offline, rateAPI, weather, ratesAt

        // Members
        case membersDirectory, addMember, editMember, exportMembers, name, phone, email
        case noMembersYet, noMembersHint

        // Settings
        case appearance, urduLanguage, theme, themeSystem, themeLight, themeDark
        case accentColor, accentGreen, accentBlue, accentRed, accentYellow
        // History parity with the Android app
        case weeklySummary, totalSpend, transactionsShort, avgValue, topCustomer, totalTax
        case totalDiscount, startDate, endDate, clearDates, selectAll, pinReceipt
        case unpinReceipt, pinnedHeader, selectMode, shareSelected, printSelected, deleteSelected
        case dateFilter, generateInsight, regenerateInsight, showPage1, showPage2, massPrintOption
        case massPrintPage1, massPrintPage2, massPrintBoth, printOptions, confirmDeleteSelected
        case security, appLock, appLockHint, biometrics
        case customPasscodeLock, customPasscodeHint, enterNewPasscode, confirmNewPasscode
        case cancel, update, passcodeMismatch, passcodeTooShort
        case signature, createSignature, removeSignature
        case customCurrency, addThisCurrency
        case googleSignIn, googleSignInHint, signInWithGoogle, signOut
        case backupAndRestore, uploadBackup, shareBackupFile, restoreFromBackup
        case dataManagement, deleteAllReceipts, deleteAllConfirm
        case information, version, app
        case contactUs, mail, web, social, contactResponseNote

        // Categories
        case categoryShopping, categoryGroceries, categoryFood, categoryFuel, categoryTravel
        case categoryUtilities, categoryHealth, categoryEducation, categoryServices, categoryOther

        // Payment methods
        case methodCash, methodApplePay, methodCard, methodBankTransfer
        case methodEasypaisa, methodJazzcash, methodCredit
        case methodMobileWallet, methodGoogleWallet, methodGooglePay, methodKlarna, methodPayPak

        // Discounts
        case discountNone, discountPercentage, discountFixed

        // Watch
        case openOnIPhoneToSync, openOnIPhoneToSyncRates, syncedJustNow

        // Two-page memo
        case issuedBy, accountEmail
        case pageTwo, placeStore, customerDetails, customerAddress
        case issuerAccount, notePageTwoLabel, each, noteTwoPrivateHint
        case prefilledFooters, footerOneDefault, footerTwoDefault, lockFooterOne, lockFooterTwo, footerLockedHint
        case gotIt, infoDiscountBody, infoTaxBody, infoCashBody, infoScannerBody, infoDetailsBody
        case switchLanguageTitle, switchLanguageBody, switchLanguageConfirm, switchLanguageCancel, infoUrduLanguage, infoLockFooter, watchLanguageInfo
        case lockSignature, infoLockSignature
        case extraFees, infoExtraFees, scanning, showTaxBreakdown, infoShowTaxBreakdown, includeScanFees, infoIncludeScanFees
        case bulkTitle, bulkHint, bulkPick, bulkClear, bulkSave, bulkEdit, bulkWaiting, bulkScanning, bulkDone, bulkFailed, bulkAllDone, bulkEtaCalculating, bulkEtaMinutes, bulkEtaSeconds, bulkProgress, bulkReceiptNumber, bulkScanTile
        case allowBulkCellular, infoAllowBulkCellular, infoBulk, bulkNetworkNote, bulkWaitingNetwork
        case appSounds, infoAppSounds
        case aiTitle, aiHint, aiPlaceholder, aiSend, aiThinking, aiError, splitBill, splitCustomer1, splitCustomer2, splitSummary
        case aiModelInfo, aiDisclaimer, aiVoice, aiListening, aiPencilInfo
        case aiSubtitle, aiEmptyTitle, aiSuggest1, aiSuggest2, aiSuggest3, aiNewChat, aiHistory, aiHistoryEmpty

        // Misc
        case cloudBackupAndSync, connected, notConnected, syncing, syncFailed, done, save, retry, ok
        case syncNow, backUpNow, backingUp, backupReady, backupFailed, backupNeedsNoAccount
        case scannerHint, signHere, applePencilOnly
        case totalWithoutDiscount, totalWithoutTax, searchCurrencies, iranianToman
        case currencyCodeExample, currencySymbol, removePasscode, clearSignature
        case receiptsOnThisDevice

        // Products / Price List
        case products, priceList, addNewProduct, editProduct, searchProducts
        case barcode, barcodeInUse, stock, lowStock, sellValue, unit
        case filterAll, filterActive, noProductsYet, noProductsHint

        // Markup
        case markupTools, pageLabel, addNote

        // Website
        case websitePage, newsUpdates, downloadPage, supportPage
        case privacyPolicy, termsOfUse, trademarksPage
        case explore, supportAndLegal
        case platformMobile, platformWearables, platformSpatial
        case platformDriving, platformLanguages, platformWeb
    }

    static func string(_ key: Key, language: AppLanguage) -> String {
        switch language {
        case .english: return english[key] ?? key.rawValue
        case .urdu: return urdu[key] ?? english[key] ?? key.rawValue
        case .chinese: return chinese[key] ?? english[key] ?? key.rawValue
        case .arabic: return arabic[key] ?? english[key] ?? key.rawValue
        case .englishUS, .englishNZ: return english[key] ?? key.rawValue
        case .chineseTraditional: return chineseTraditional[key] ?? chinese[key] ?? english[key] ?? key.rawValue
        case .spanish: return spanish[key] ?? english[key] ?? key.rawValue
        case .persian: return persian[key] ?? english[key] ?? key.rawValue
        case .punjabi: return punjabi[key] ?? english[key] ?? key.rawValue
        case .punjabiShahmukhi: return punjabiShahmukhi[key] ?? english[key] ?? key.rawValue
        }
    }
}

// MARK: - Environment plumbing

private struct AppLanguageKey: EnvironmentKey {
    static let defaultValue: AppLanguage = .english
}

extension EnvironmentValues {
    var appLanguage: AppLanguage {
        get { self[AppLanguageKey.self] }
        set { self[AppLanguageKey.self] = newValue }
    }
}

extension View {
    /// Applies the language *and* mirrors the layout for Urdu in one call.
    func appLanguage(_ language: AppLanguage) -> some View {
        environment(\.appLanguage, language)
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.locale, language.locale)
    }
}

/// `Text(.dashboard)` — reads the active language straight out of the environment.
struct LocalizedText: View {
    @Environment(\.appLanguage) private var language
    private let key: L10n.Key

    init(_ key: L10n.Key) { self.key = key }

    var body: some View {
        Text(L10n.string(key, language: language))
    }
}

extension Text {
    init(_ key: L10n.Key, language: AppLanguage) {
        self.init(L10n.string(key, language: language))
    }
}
