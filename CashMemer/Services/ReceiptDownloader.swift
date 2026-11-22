import CoreData
import Foundation

/// Saves a PDF of each receipt as soon as it is generated — the iOS counterpart of Android's
/// "Auto-download PDF". Covers the Generate button and receipts saved from a bulk scan.
///
/// Where it goes: the folder chosen in Settings (any Files location: iCloud Drive, On My iPhone, a
/// USB drive, a server), or by default the app's own Documents/Receipts folder, which shows up in the
/// Files app under CashMemer. The PDF is the same one the share sheet exports, with the receipt's
/// markup burned in.
@MainActor
enum ReceiptDownloader {
    private static let bookmarkKey = "settings.downloadFolderBookmark"
    private static let defaultFolder = "Receipts"

    // MARK: Folder choice

    static func chooseFolder(_ url: URL, settings: AppSettings) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
        settings.downloadFolderName = url.lastPathComponent
    }

    static func useDefaultFolder(settings: AppSettings) {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        settings.downloadFolderName = nil
    }

    static func locationLabel(settings: AppSettings) -> String {
        settings.downloadFolderName ?? "CashMemer / \(defaultFolder)"
    }

    // MARK: Saving

    /// Saves PDFs of [receipts] if Auto-download is on, then tells the user how it went.
    static func saveAndAnnounce(_ receipts: [CDReceipt], settings: AppSettings) {
        guard settings.autoDownloadPDF, !receipts.isEmpty else { return }
        var saved = 0
        for receipt in receipts where (try? save(receipt, settings: settings)) != nil { saved += 1 }

        let language = settings.language
        let where_ = locationLabel(settings: settings)
        if saved == 0 {
            ToastCenter.shared.show(L10n.string(.pdfSaveFailed, language: language))
        } else if receipts.count == 1 {
            ToastCenter.shared.show(String(format: L10n.string(.pdfSavedTo, language: language), where_))
        } else {
            ToastCenter.shared.show(String(format: L10n.string(.pdfsSavedTo, language: language), saved, where_))
        }
    }

    @discardableResult
    static func save(_ receipt: CDReceipt, settings: AppSettings) throws -> URL {
        let memo = MemoSnapshot(receipt: receipt)
        let markup = MemoMarkup.decode(receipt.markupJSON)
        guard let pdf = MemoPrinter.pdfData(memo: memo, markup: markup, language: settings.language) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let name = fileName(for: receipt)

        if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
            var stale = false
            if let folder = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                let accessing = folder.startAccessingSecurityScopedResource()
                defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
                return try write(pdf, named: name, in: folder)
            }
        }
        let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        return try write(pdf, named: name, in: documents.appendingPathComponent(defaultFolder, isDirectory: true))
    }

    private static func write(_ pdf: Data, named name: String, in folder: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        // Never overwrite an earlier download: "…pdf", "… (1).pdf", "… (2).pdf".
        let base = (name as NSString).deletingPathExtension
        var target = folder.appendingPathComponent(name)
        var n = 1
        while fm.fileExists(atPath: target.path) {
            target = folder.appendingPathComponent("\(base) (\(n)).pdf")
            n += 1
        }
        try pdf.write(to: target, options: .atomic)
        return target
    }

    /// Same pattern as Android: Receipt_<number>___<store>___<date>___Cash_Memer.pdf
    private static func fileName(for receipt: CDReceipt) -> String {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmm"
        func clean(_ text: String) -> String {
            text.components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }.joined(separator: "_")
        }
        let store = clean(receipt.storeName.isEmpty ? receipt.title : receipt.storeName)
        let parts = ["Receipt_\(clean(receipt.number))", store.isEmpty ? "Store" : store,
                     stamp.string(from: Date()), "Cash_Memer"]
        return parts.joined(separator: "___") + ".pdf"
    }
}
