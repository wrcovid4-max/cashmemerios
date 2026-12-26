#if os(iOS)
import Combine
import CoreData
import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Keeps Core Data and Firestore in step automatically.
///
/// Documents live under `users/{uid}`, and the uid is the Firebase Auth user the
/// Google account maps to — the same uid the Android app signs in as, which is
/// what makes the two apps one dataset rather than two.
///
/// Conflicts are settled last-write-wins on `updatedAt`. That is the right trade
/// for a single person's receipt book: edits from two devices at once are rare,
/// and a silently discarded newer edit would be worse than a merge dialog nobody
/// wants to read.
@MainActor
final class FirestoreSyncService: ObservableObject {
    static let shared = FirestoreSyncService()

    enum Status: Equatable {
        case signedOut
        case idle
        case syncing
        case synced(Date)
        case failed(String)
    }

    @Published private(set) var status: Status = .signedOut

    /// The Android app's collection name, confirmed from the console breadcrumb:
    /// `users/{uid}/cashMemos`. This was `receipts` — a name invented when the
    /// sync was written — so the listener attached to an empty collection and
    /// reported success while every existing memo sat untouched next to it.
    private static let receiptsCollection = "cashMemos"
    /// The current Android app (CashMemerAS) keeps its receipts here; read-only on iOS.
    private static let currentReceiptsCollection = "receipts"
    private static let membersCollection = "members"

    /// The products collection is *discovered* rather than named. Guessing
    /// `receipts` cost days on the memo side, and the client SDK cannot list
    /// subcollections, so instead each of these is read once and the first
    /// holding product-shaped documents wins.
    private static let productCollectionCandidates = [
        "products", "product", "priceList", "priceLists", "prices",
        "inventory", "stock", "catalog", "catalogue", "items", "barcodes"
    ]

    private let database = Firestore.firestore()
    private var receiptListener: ListenerRegistration?
    private var currentReceiptListener: ListenerRegistration?
    private var memberListener: ListenerRegistration?
    private var productListener: ListenerRegistration?
    /// Where products are written. Set by discovery; falls back to the first
    /// candidate so a product created here still reaches the cloud on an account
    /// that has none yet.
    private var productCollection = "products"
    private var saveObserver: NSObjectProtocol?
    private var settingsListener: ListenerRegistration?
    private var settingsObserver: AnyCancellable?
    private weak var settings: AppSettings?
    /// Guards the same echo loop the receipts have: applying remote preferences
    /// changes AppSettings, which would immediately push them back out.
    private var isApplyingSettings = false
    private var context: NSManagedObjectContext?
    private var isPushingAll = false

    /// Set while remote documents are being written into Core Data, so the save
    /// they trigger is not echoed straight back to Firestore.
    ///
    /// A lock-guarded box rather than a plain `Bool`, for two reasons that are
    /// really the same reason. Core Data posts `NSManagedObjectContextDidSave`
    /// from inside `context.save()`, and the observer closure is non-isolated as
    /// far as the compiler is concerned — a main-actor property could only be
    /// read after hopping to the main actor, which is a run-loop turn too late.
    /// By then the flag has been cleared and every inbound change echoes
    /// straight back out to Firestore. Being `Sendable`, this reads correctly
    /// from the observer without a hop.
    private nonisolated let applyingRemote = RemoteApplyFlag()

    private init() {}

    private var uid: String? { Auth.auth().currentUser?.uid }

    // MARK: - Lifecycle

    func start(context: NSManagedObjectContext, settings: AppSettings? = nil) {
        self.context = context
        if let settings = settings { self.settings = settings }

        guard let uid = uid else {
            status = .signedOut
            return
        }

        stopListening()
        status = .syncing

        listenForReceipts(uid: uid, context: context)
        listenForCurrentReceipts(uid: uid, context: context)
        listenForMembers(uid: uid, context: context)
        Task { await discoverProducts(uid: uid, context: context) }
        observeLocalSaves(context: context)
        if let settings = self.settings {
            listenForSettings(uid: uid, settings: settings)
            observeLocalSettings(uid: uid, settings: settings)
        }

        // Anything created before sign-in still needs to reach the cloud.
        Task { await pushAll(context: context) }

        // Diagnostic: reports which collections under users/{uid} actually hold
        // documents, since the client SDK cannot list subcollections.
        Task { await SyncDiagnostics.probe(uid: uid, database: database) }
    }

    func stop() {
        stopListening()
        status = .signedOut
    }

    private func stopListening() {
        receiptListener?.remove()
        currentReceiptListener?.remove()
        currentReceiptListener = nil
        memberListener?.remove()
        productListener?.remove()
        settingsListener?.remove()
        settingsListener = nil
        settingsObserver?.cancel()
        settingsObserver = nil
        receiptListener = nil
        memberListener = nil
        productListener = nil
        if let saveObserver = saveObserver {
            NotificationCenter.default.removeObserver(saveObserver)
            self.saveObserver = nil
        }
    }

    // MARK: - Remote → local

    private func listenForReceipts(uid: String, context: NSManagedObjectContext) {
        receiptListener = database.collection("users").document(uid).collection(Self.receiptsCollection)
            .addSnapshotListener { [weak self] snapshot, error in
                // Firestore calls back on the main queue, but that is a runtime
                // promise the compiler cannot see, so hop explicitly.
                Task { @MainActor in
                    guard let self = self else { return }
                    if let error = error {
                        self.status = .failed(error.localizedDescription)
                        return
                    }
                    guard let snapshot = snapshot else { return }
                    self.applyReceiptChanges(snapshot.documentChanges, context: context)
                }
            }
    }

    /// Receipts written by the current Android app. Same handler as the original collection: each
    /// document is recognised by its shape, and `applyReceiptChanges` treats this shape as a read-only mirror.
    private func listenForCurrentReceipts(uid: String, context: NSManagedObjectContext) {
        currentReceiptListener = database.collection("users").document(uid)
            .collection(Self.currentReceiptsCollection)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self = self, error == nil, let snapshot = snapshot else { return }
                    self.applyReceiptChanges(snapshot.documentChanges, context: context)
                }
            }
    }

    private func applyReceiptChanges(_ changes: [DocumentChange], context: NSManagedObjectContext) {
        guard !changes.isEmpty else {
            status = .synced(Date())
            return
        }

        applyingRemote.isSet = true
        var androidCount = 0
        var appliedCount = 0
        defer {
            applyingRemote.isSet = false
            status = .synced(Date())
            NSLog(
                "CashMemer sync: %d change(s) in, %d Android-shaped, %d applied, %d receipts stored",
                changes.count, androidCount, appliedCount, Self.localReceiptCount(in: context)
            )
        }

        for change in changes {
            let document = change.document.data()
            let documentID = change.document.documentID

            // Android and iOS write different shapes into the same account, so
            // each document is identified by what it looks like rather than by
            // where it is. Android's `id` is the printed receipt number, not a
            // UUID, so its local id is derived from the Firestore document id.
            let isAndroid = AndroidReceiptDocument.matches(document)
            let isCurrent = AndroidReceiptDocument.isCurrent(document)
            if isAndroid { androidCount += 1 }
            let id: UUID
            if let ours = (document["uuid"] as? String).flatMap(UUID.init(uuidString:)) {
                // Written by this app into Android's collection — keep its identity.
                id = ours
            } else if isCurrent {
                // The current Android app numbers its receipts per phone, so its ids can
                // collide with the original app's; namespace them.
                id = AndroidReceiptDocument.localID(forDocument: "v2.\(documentID)")
            } else if isAndroid {
                id = AndroidReceiptDocument.localID(forDocument: documentID)
            } else if let parsed = (document["id"] as? String).flatMap(UUID.init(uuidString:)) {
                id = parsed
            } else {
                // Neither shape. Worth naming rather than dropping in silence —
                // that silence is what hid the Android receipts in the first place.
                NSLog("CashMemer sync: skipped %@, unrecognised shape, keys: %@",
                      documentID, Array(document.keys).sorted().joined(separator: ","))
                continue
            }

            let request = CDReceipt.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            request.fetchLimit = 1
            let existing = try? context.fetch(request).first

            switch change.type {
            case .removed:
                if let existing = existing { context.delete(existing) }
            case .added, .modified:
                // A local edit newer than the remote one wins and is pushed back.
                // Android's timestamps are epoch milliseconds; read as seconds
                // they land in the year 58,000 and every local edit would lose.
                let remoteDate: Date
                if isCurrent {
                    remoteDate = AndroidReceiptDocument.date(document["updatedAt"])
                        ?? AndroidReceiptDocument.date(document["createdAt"]) ?? .distantPast
                } else if isAndroid {
                    remoteDate = AndroidReceiptDocument.date(document["lastModified"]) ?? .distantPast
                } else {
                    remoteDate = ReceiptDocument.date(document["updatedAt"]) ?? .distantPast
                }
                // All current Android receipts now use last-write-wins in both directions.
                // Timestamps travel as whole milliseconds; ignore a sub-millisecond difference so a receipt that was
                // just pushed isn't seen as "newer than itself" and pushed again forever.
                if let existing = existing, let localDate = existing.updatedAt,
                   localDate.timeIntervalSince(remoteDate) > 0.001 {
                    Task { await push(receipt: existing) }
                    continue
                }
                let receipt = existing ?? CDReceipt(context: context)
                if existing == nil { receipt.id = id }
                if isAndroid {
                    AndroidReceiptDocument.apply(
                        document,
                        to: receipt,
                        documentID: documentID,
                        in: context
                    )
                } else {
                    ReceiptDocument.apply(document, to: receipt, in: context)
                }
                appliedCount += 1
            }
        }

        saveQuietly(context)
    }

    private func listenForMembers(uid: String, context: NSManagedObjectContext) {
        memberListener = database.collection("users").document(uid).collection(Self.membersCollection)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self = self, error == nil, let snapshot = snapshot else { return }
                    self.applyMemberChanges(snapshot.documentChanges, context: context)
                }
            }
    }

    private func applyMemberChanges(_ changes: [DocumentChange], context: NSManagedObjectContext) {
        guard !changes.isEmpty else { return }

        applyingRemote.isSet = true
        defer { applyingRemote.isSet = false }

        for change in changes {
            let document = change.document.data()
            let isCurrent = AndroidMemberDocument.isCurrent(document)
            let id: UUID
            if let parsed = (document["id"] as? String).flatMap(UUID.init(uuidString:)) {
                id = parsed
            } else if isCurrent {
                id = AndroidMemberDocument.localID(documentID: change.document.documentID, document: document)
            } else {
                continue
            }

            let request = CDMember.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            request.fetchLimit = 1
            var existing = try? context.fetch(request).first
            // Same person already created on this device: adopt it rather than duplicate it.
            if isCurrent, existing == nil, change.type != .removed {
                existing = AndroidMemberDocument.existingMatch(for: document, in: context)
            }

            if change.type == .removed {
                if let existing = existing { context.delete(existing) }
                continue
            }

            if isCurrent {
                let member = existing ?? CDMember(context: context)
                if existing == nil { member.id = id }
                AndroidMemberDocument.apply(document, to: member)
                CurrentAndroidRegistry.markMember(member.id)
                continue
            }
            let remoteDate = ReceiptDocument.date(document["updatedAt"]) ?? .distantPast
            if let existing = existing, let localDate = existing.updatedAt, localDate > remoteDate {
                continue
            }
            let member = existing ?? CDMember(context: context)
            if existing == nil { member.id = id }
            ReceiptDocument.apply(document, to: member)
        }

        saveQuietly(context)
    }

    // MARK: - Settings

    /// Preferences live on the user document, merged, because Android keeps its
    /// own fields there. Last-write-wins on `settingsUpdatedAt`, same as receipts.
    private func listenForSettings(uid: String, settings: AppSettings) {
        settingsListener = database.collection("users").document(uid)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard
                        let self = self, error == nil,
                        let document = snapshot?.data(),
                        let remote = SettingsDocument.stamp(document)
                    else { return }

                    let local = settings.settingsStamp ?? .distantPast
                    guard remote > local else { return }

                    self.isApplyingSettings = true
                    SettingsDocument.apply(document, to: settings)
                    settings.settingsStamp = remote
                    // Cleared a turn later: the assignments above land on
                    // objectWillChange, which fires before this frame ends.
                    Task { @MainActor in self.isApplyingSettings = false }
                    NSLog("CashMemer sync: applied remote settings")
                }
            }
    }

    /// Debounced: changing a picker fires objectWillChange for every keystroke,
    /// and a write per keystroke is neither needed nor free.
    private func observeLocalSettings(uid: String, settings: AppSettings) {
        settingsObserver = settings.objectWillChange
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, !self.isApplyingSettings else { return }
                Task { @MainActor in await self.pushSettings(uid: uid, settings: settings) }
            }
    }

    private func pushSettings(uid: String, settings: AppSettings) async {
        let stamp = Date()
        let payload = SettingsDocument.dictionary(from: settings, stamp: stamp)
        do {
            // merge, so Android's account fields and draft survive.
            try await database.collection("users").document(uid).setData(payload, merge: true)
            settings.settingsStamp = stamp
        } catch {
            NSLog("CashMemer sync: settings push failed — %@", error.localizedDescription)
        }
    }

    // MARK: - Products

    /// Finds which collection holds the catalogue, then listens to it.
    private func discoverProducts(uid: String, context: NSManagedObjectContext) async {
        for name in Self.productCollectionCandidates {
            guard
                let snapshot = try? await database.collection("users").document(uid)
                    .collection(name).limit(to: 1).getDocuments(),
                let first = snapshot.documents.first,
                AndroidProductDocument.matches(first.data())
            else { continue }

            NSLog("CashMemer sync: products found in users/<uid>/%@", name)
            productCollection = name
            listenForProducts(uid: uid, collection: name, context: context)
            return
        }
        NSLog("CashMemer sync: no product collection found under users/<uid>")
    }

    private func listenForProducts(uid: String, collection: String, context: NSManagedObjectContext) {
        productListener?.remove()
        productListener = database.collection("users").document(uid).collection(collection)
            .addSnapshotListener { [weak self] snapshot, error in
                Task { @MainActor in
                    guard let self = self, error == nil, let snapshot = snapshot else { return }
                    self.applyProductChanges(snapshot.documentChanges, context: context)
                }
            }
    }

    private func applyProductChanges(_ changes: [DocumentChange], context: NSManagedObjectContext) {
        guard !changes.isEmpty else { return }

        applyingRemote.isSet = true
        defer { applyingRemote.isSet = false }

        var applied = 0
        for change in changes {
            let document = change.document.data()
            guard AndroidProductDocument.matches(document) else { continue }
            let id = AndroidProductDocument.localID(document, documentID: change.document.documentID)
            let isCurrent = AndroidProductDocument.isCurrent(document)

            let request = CDProduct.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            request.fetchLimit = 1
            var existing = try? context.fetch(request).first
            // Same product already created on this device: adopt it rather than duplicate it.
            if isCurrent, existing == nil, change.type != .removed {
                existing = AndroidProductDocument.existingMatch(for: document, in: context)
            }

            if change.type == .removed {
                if let existing = existing { context.delete(existing) }
                continue
            }

            let product: CDProduct
            if let existing = existing {
                product = existing
            } else {
                // `make` sets id and createdAt; both are non-optional with no
                // model default, and reading them unset traps.
                product = CDProduct.make(in: context)
                product.id = id
            }
            AndroidProductDocument.apply(document, to: product)
            if isCurrent { CurrentAndroidRegistry.markProduct(product.id) }
            applied += 1
        }

        NSLog("CashMemer sync: %d product change(s) in, %d applied", changes.count, applied)
        saveQuietly(context)
    }

    private func saveQuietly(_ context: NSManagedObjectContext) {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            // A throw here loses every change just applied, so it is worth more
            // than a status pill: Core Data's validation errors name the offending
            // attribute only in userInfo.
            NSLog("CashMemer sync: save failed — %@", (error as NSError).userInfo.description)
            context.rollback()
            status = .failed(error.localizedDescription)
        }
    }

    /// Purely for the diagnostic line; a count is cheap and a fetch of everything is not.
    private static func localReceiptCount(in context: NSManagedObjectContext) -> Int {
        (try? context.count(for: CDReceipt.fetchRequest())) ?? -1
    }

    // MARK: - Local → remote

    private func observeLocalSaves(context: NSManagedObjectContext) {
        // `queue: nil` is deliberate. It makes the block run synchronously on the
        // thread that posted the save, which is the only point at which
        // `applyingRemote` still reflects the save being observed. Handing this
        // to `.main` queues the block for the next run-loop turn — by then the
        // flag has been cleared, the guard below never fires, and every receipt
        // arriving from Android is pushed straight back to Firestore.
        saveObserver = NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextDidSave,
            object: context,
            queue: nil
        ) { [weak self] notification in
            guard let self = self, !self.applyingRemote.isSet else { return }
            // Read the changes here, on the thread that posted the save, then hand over only the sets.
            let info = notification.userInfo ?? [:]
            let changes = SaveChanges(
                inserted: info[NSInsertedObjectsKey] as? Set<NSManagedObject> ?? [],
                updated: info[NSUpdatedObjectsKey] as? Set<NSManagedObject> ?? [],
                deleted: info[NSDeletedObjectsKey] as? Set<NSManagedObject> ?? []
            )
            Task { @MainActor in await self.pushChanges(changes) }
        }
    }

    private func pushChanges(_ changes: SaveChanges) async {
        let inserted = changes.inserted
        let updated = changes.updated
        let deleted = changes.deleted

        var changedReceipts: [UUID: CDReceipt] = [:]
        var changedMembers: [UUID: CDMember] = [:]
        var changedProducts: [UUID: CDProduct] = [:]
        for object in inserted.union(updated) {
            if let receipt = object as? CDReceipt {
                changedReceipts[receipt.id] = receipt
            } else if let member = object as? CDMember {
                changedMembers[member.id] = member
            } else if let product = object as? CDProduct {
                changedProducts[product.id] = product
            } else if let item = object as? CDReceiptItem, let parent = item.receipt {
                // Many line items can change in one save; the parent memo is one
                // Firestore document and must only be uploaded once per save.
                changedReceipts[parent.id] = parent
            }
        }
        for receipt in changedReceipts.values { await push(receipt: receipt) }
        for member in changedMembers.values { await push(member: member) }
        for product in changedProducts.values { await push(product: product) }

        for object in deleted {
            if let receipt = object as? CDReceipt {
                if receipt.remoteDocID?.hasPrefix(AndroidReceiptDocument.currentPrefix) == true { continue }
                await delete(documentID: receipt.remoteDocID ?? receipt.id.uuidString, from: Self.receiptsCollection)
            } else if let member = object as? CDMember {
                if CurrentAndroidRegistry.isMember(member.id) { continue }
                await delete(documentID: member.id.uuidString, from: Self.membersCollection)
            } else if let product = object as? CDProduct {
                if CurrentAndroidRegistry.isProduct(product.id) { continue }
                await delete(documentID: product.id.uuidString, from: productCollection)
            }
        }
    }

    @discardableResult
    func push(receipt: CDReceipt, touch: Bool = true) async -> Bool {
        guard let uid = uid else { return false }
        let isMirror = receipt.remoteDocID?.hasPrefix(AndroidReceiptDocument.currentPrefix) == true
        // Current Android receipts participate in bidirectional sync by default.
        // A successful iOS save must reach users/{uid}/receipts so CashMemerAS
        // can import it on its next reconciliation.
        // Stamp the edit so the other device can tell which copy is newer.
        if touch { receipt.updatedAt = Date() }
        else if receipt.updatedAt == nil { receipt.updatedAt = receipt.createdAt }

        // Always write the interoperable current-Android document. This is the
        // shared contract consumed by CashMemerAS, regardless of the optional
        // legacy-app compatibility setting.
        let wroteCurrent = await pushCurrent(receipt, uid: uid, includeClassification: !isMirror)
        if isMirror { return wroteCurrent }

        // One collection, one shape. Everything is written the way Android reads
        // it, plus a few iOS-only fields Android ignores, so a memo created here
        // shows up on the phone rather than sitting in a format it cannot parse.
        let payload = AndroidReceiptDocument.dictionary(from: receipt)
        // Android-derived memos go back to their own document; iOS-created ones
        // use their UUID, which is stable without having to be stored.
        let id = (receipt.remoteDocID?.isEmpty == false) ? receipt.remoteDocID! : receipt.id.uuidString

        do {
            try await database.collection("users").document(uid)
                .collection(Self.receiptsCollection).document(id).setData(payload, merge: false)
            status = .synced(Date())
            return true
        } catch {
            status = .failed(error.localizedDescription)
            return false
        }
    }

    /// Writes one receipt to `users/{uid}/receipts/{id}` the way the current Android app reads it. Merge
    /// write: fields Android keeps that iOS doesn't know about are left as they are.
    private func pushCurrent(_ receipt: CDReceipt, uid: String, includeClassification: Bool) async -> Bool {
        let id = AndroidReceiptDocument.currentID(for: receipt)
        do {
            try await database.collection("users").document(uid)
                .collection(Self.currentReceiptsCollection).document(String(id))
                .setData(AndroidReceiptDocument.currentFields(for: receipt, includeClassification: includeClassification),
                         merge: true)
            if receipt.remoteDocID?.isEmpty != false {
                // Adopt the current-app id so the copy that comes back from this collection is recognised
                // as this receipt rather than a second one.
                receipt.remoteDocID = AndroidReceiptDocument.currentPrefix + String(id)
            }
            return true
        } catch {
            status = .failed(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func push(member: CDMember, touch: Bool = true) async -> Bool {
        guard let uid = uid else { return false }
        if touch { member.updatedAt = Date() }
        else if member.updatedAt == nil { member.updatedAt = member.createdAt }
        var payload = ReceiptDocument.dictionary(from: member)
        payload["memberUuid"] = member.id.uuidString
        payload["syncId"] = member.id.uuidString

        do {
            try await database.collection("users").document(uid)
                .collection(Self.membersCollection).document(member.id.uuidString).setData(payload, merge: false)
            return true
        } catch {
            status = .failed(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func push(product: CDProduct, touch: Bool = true) async -> Bool {
        guard let uid = uid else { return false }
        if touch { product.updatedAt = Date() }
        else if product.updatedAt == nil { product.updatedAt = product.createdAt }
        let payload = AndroidProductDocument.dictionary(from: product)
        do {
            try await database.collection("users").document(uid)
                .collection(productCollection).document(product.id.uuidString)
                .setData(payload, merge: false)
            return true
        } catch {
            status = .failed(error.localizedDescription)
            return false
        }
    }

    private func delete(documentID: String, from collection: String) async {
        guard let uid = uid, !documentID.isEmpty else { return }
        try? await database.collection("users").document(uid)
            .collection(collection).document(documentID).delete()
    }

    /// Full push, used on first sign-in and from the manual upload button.
    func pushAll(context: NSManagedObjectContext) async {
        guard uid != nil, !isPushingAll else { return }
        isPushingAll = true
        defer { isPushingAll = false }
        status = .syncing

        // Receipts that came from Android are skipped. Android owns those
        // documents, and a bulk re-push would write this device's copy over the
        // original — including a copy that imported badly. Real edits still reach
        // them through the save observer.
        let receipts = (try? context.fetch(CDReceipt.fetchRequest())) ?? []
        for receipt in receipts where (receipt.remoteDocID ?? "").isEmpty {
            await push(receipt: receipt, touch: false)
        }

        let members = (try? context.fetch(CDMember.allRequest())) ?? []
        for member in members {
            await push(member: member, touch: false)
        }

        let products = (try? context.fetch(CDProduct.allRequest())) ?? []
        for product in products {
            await push(product: product, touch: false)
        }

        status = .synced(Date())
    }
}

/// A `Bool` readable and writable from any isolation context.
///
/// Exists so `FirestoreSyncService.applyingRemote` can be checked synchronously
/// from the Core Data save notification, which arrives in a non-isolated closure.
private final class RemoteApplyFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isSet: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
        set {
            lock.lock()
            value = newValue
            lock.unlock()
        }
    }
}

/// The changed objects from one save. Created on the posting thread, then used on the main actor.
struct SaveChanges: @unchecked Sendable {
    let inserted: Set<NSManagedObject>
    let updated: Set<NSManagedObject>
    let deleted: Set<NSManagedObject>
}
#else
import Combine
import CoreData

/// Vision Pro has no prebuilt Firestore, so cloud database sync is off there.
@MainActor
final class FirestoreSyncService: ObservableObject {
    static let shared = FirestoreSyncService()
    enum Status: Equatable {
        case signedOut, idle, syncing
        case synced(Date)
        case failed(String)
    }
    @Published private(set) var status: Status = .signedOut
    func start(context: NSManagedObjectContext, settings: AppSettings? = nil) {}
    func stop() {}
    @discardableResult func push(receipt: CDReceipt, touch: Bool = true) async -> Bool { false }
    @discardableResult func push(member: CDMember, touch: Bool = true) async -> Bool { false }
    @discardableResult func push(product: CDProduct, touch: Bool = true) async -> Bool { false }
    func pushAll(context: NSManagedObjectContext) async {}
}
#endif
