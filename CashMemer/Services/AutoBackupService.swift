import CoreData
import Foundation

/// Daily automatic backup — the iOS counterpart of Android's "Automatic Backup".
///
/// Android schedules a WorkManager job. iOS gives apps no reliable timer, so the snapshot is taken
/// when the app next comes to the foreground (or goes to the background) after at least ~a day, which in
/// a shop that opens the app daily is the same cadence. The file goes into the folder the user
/// chose (any Files location: iCloud Drive, On My iPhone, a USB drive…) or, if none was chosen, into
/// the app's own Documents/Backups folder, which shows up in the Files app. The newest seven are kept.
@MainActor
enum AutoBackupService {
    private static let keepCount = 7
    private static let minimumInterval: TimeInterval = 20 * 3600
    private static let bookmarkKey = "settings.autoBackupFolderBookmark"

    // MARK: Folder choice

    static func chooseFolder(_ url: URL, settings: AppSettings) {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
        settings.autoBackupFolderName = url.lastPathComponent
    }

    static func clearFolder(settings: AppSettings) {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        settings.autoBackupFolderName = nil
    }

    // MARK: Running

    /// Takes a snapshot if the setting is on and one is due. Returns true if a backup was written.
    @discardableResult
    static func runIfDue(context: NSManagedObjectContext, settings: AppSettings, force: Bool = false) -> Bool {
        guard settings.autoBackup else { return false }
        if !force, let last = settings.lastAutoBackup, Date().timeIntervalSince(last) < minimumInterval { return false }
        do {
            let source = try BackupArchive.export(context: context)
            try store(source)
            settings.lastAutoBackup = Date()
            return true
        } catch {
            return false
        }
    }

    private static func store(_ source: URL) throws {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd"
        let name = "CashMemer-Backup-\(stamp.string(from: Date())).\(source.pathExtension.isEmpty ? "json" : source.pathExtension)"

        if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
            var stale = false
            if let folder = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                let accessing = folder.startAccessingSecurityScopedResource()
                defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
                try write(source, as: name, in: folder)
                return
            }
        }
        let documents = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                    appropriateFor: nil, create: true)
        try write(source, as: name, in: documents.appendingPathComponent("Backups", isDirectory: true))
    }

    private static func write(_ source: URL, as name: String, in folder: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appendingPathComponent(name)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.copyItem(at: source, to: destination)

        // Keep only the newest few of OUR files; never touch anything else in the folder.
        let ours = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("CashMemer-Backup-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in ours.dropFirst(keepCount) { try? fm.removeItem(at: old) }
    }
}
