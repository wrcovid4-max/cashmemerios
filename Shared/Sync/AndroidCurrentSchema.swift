import CoreData
import Foundation

/// Support for the **current** Android app (CashMemerAS).
///
/// The first iOS sync was built against the original Cash Memer Android app, which wrote
/// `users/{uid}/cashMemos` with fields like `place`, `timestamp` and an `items` array. The current
/// Android app writes `users/{uid}/receipts` (plus `products` and `members`) with a different shape:
/// `placeName`, `createdAt`, `itemsJson` (a JSON string), `taxPercent`, `notesPage1/2`, `issuerName`,
/// `annotationsJson`, numeric row ids, and products with `price` / `purchasePrice` / `archived`.
///
/// These types let iOS **read** that shape. Records that arrive this way are mirrors: they are never
/// written back (Android owns those documents and keys them by its own numeric row ids, which iOS
/// cannot mint without colliding), and local edits to a mirror stay local until Android changes it.
enum CurrentAndroidRegistry {
    private static let memberKey = "cashmemer.currentAndroid.memberIDs"
    private static let productKey = "cashmemer.currentAndroid.productIDs"

    static func isMember(_ id: UUID) -> Bool { load(memberKey).contains(id.uuidString) }
    static func isProduct(_ id: UUID) -> Bool { load(productKey).contains(id.uuidString) }
    static func markMember(_ id: UUID) { insert(id, memberKey) }
    static func markProduct(_ id: UUID) { insert(id, productKey) }

    private static func load(_ key: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    private static func insert(_ id: UUID, _ key: String) {
        var set = load(key)
        guard set.insert(id.uuidString).inserted else { return }
        UserDefaults.standard.set(Array(set), forKey: key)
    }
}

enum AndroidMemberDocument {
    /// A member document from the current Android app: numeric `id`, no UUID.
    static func isCurrent(_ document: [String: Any]) -> Bool {
        !(document["id"] is String) && document["name"] != nil
    }

    static func localID(documentID: String) -> UUID {
        AndroidReceiptDocument.localID(forDocument: "member.\(documentID)")
    }

    /// An existing iOS-made member that is the same person, so a mirrored copy adopts it instead of duplicating it.
    static func existingMatch(for document: [String: Any], in context: NSManagedObjectContext) -> CDMember? {
        let name = (document["name"] as? String ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty else { return nil }
        let phone = (document["phone"] as? String ?? "").filter(\.isNumber)
        let members = (try? context.fetch(CDMember.allRequest())) ?? []
        return members.first {
            $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name
                && $0.phone.filter(\.isNumber) == phone
        }
    }

    static func apply(_ document: [String: Any], to member: CDMember) {
        let created = AndroidReceiptDocument.date(document["createdAt"]) ?? Date()
        member.name = document["name"] as? String ?? ""
        member.phone = document["phone"] as? String ?? ""
        member.email = document["email"] as? String ?? ""
        // iOS members have no address field; keep Android's so it isn't lost.
        var notes = document["notes"] as? String ?? ""
        if let address = document["address"] as? String, !address.isEmpty, !notes.contains(address) {
            notes = notes.isEmpty ? address : notes + "\n" + address
        }
        member.notes = notes
        member.createdAt = created
        member.updatedAt = created
    }
}

extension AndroidProductDocument {
    /// A product document from the current Android app (`price`, `purchasePrice`, `archived`, `inPriceList`).
    static func isCurrent(_ document: [String: Any]) -> Bool {
        document["purchasePrice"] != nil || document["inPriceList"] != nil
            || (document["archived"] != nil && document["isArchived"] == nil)
    }

    /// An iOS-made product that is the same item, so a mirrored copy adopts it instead of duplicating it.
    static func existingMatch(for document: [String: Any], in context: NSManagedObjectContext) -> CDProduct? {
        let barcode = (document["barcode"] as? String ?? "").trimmingCharacters(in: .whitespaces)
        let name = (document["name"] as? String ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        let products = (try? context.fetch(CDProduct.allRequest())) ?? []
        if !barcode.isEmpty, let hit = products.first(where: { $0.barcode == barcode }) { return hit }
        guard !name.isEmpty else { return nil }
        return products.first { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name }
    }

    static func applyCurrent(_ document: [String: Any], to product: CDProduct) {
        product.name = document["name"] as? String ?? ""
        product.category = document["category"] as? String ?? ""
        let unit = document["unit"] as? String ?? ""
        product.unit = unit.isEmpty ? "piece" : unit
        // iOS products have no brand field; keep Android's brand in the notes.
        var notes = document["notes"] as? String ?? ""
        if let brand = document["brand"] as? String, !brand.isEmpty, !notes.contains(brand) {
            notes = notes.isEmpty ? brand : brand + " — " + notes
        }
        product.notes = notes
        if let price = document["price"] as? NSNumber {
            product.price = NSDecimalNumber(string: price.stringValue)
        }
        product.isArchived = document["archived"] as? Bool ?? false
        if let barcode = document["barcode"] as? String, !barcode.isEmpty { product.barcode = barcode }
        // Android tracks stock as a Double and flags "low" at 5 or fewer.
        if let stock = document["stock"] as? NSNumber { product.stock = Int32(stock.doubleValue.rounded()) }
        product.lowStockThreshold = 5
        product.updatedAt = AndroidReceiptDocument.date(document["createdAt"]) ?? Date()
    }
}

extension AndroidReceiptDocument {
    /// Document ids from the current app's `receipts` collection are stored as `v2:<id>` in `remoteDocID`.
    static let currentPrefix = "v2:"

    /// The current Android app's receipt shape. `placeName` / `itemsJson` never appear in the original app's.
    static func isCurrent(_ document: [String: Any]) -> Bool {
        document["placeName"] != nil || document["itemsJson"] != nil
    }

    static func applyCurrent(
        _ document: [String: Any],
        to receipt: CDReceipt,
        documentID: String,
        in context: NSManagedObjectContext
    ) {
        receipt.remoteDocID = currentPrefix + documentID
        receipt.number = numberText(document["id"]) ?? documentID
        let created = date(document["createdAt"]) ?? Date()
        receipt.createdAt = created
        receipt.updatedAt = created

        receipt.title = string(document["title"])
        receipt.storeName = string(document["placeName"])
        receipt.address = string(document["locationAddress"])
        receipt.latitude = (document["latitude"] as? Double).map { NSNumber(value: $0) }
        receipt.longitude = (document["longitude"] as? Double).map { NSNumber(value: $0) }

        receipt.customerName = string(document["customerName"])
        receipt.customerPhone = string(document["customerPhone"])
        receipt.customerEmail = string(document["customerEmail"])
        receipt.customerAddress = string(document["customerAddress"])

        receipt.currencyCode = string(document["currencyCode"], fallback: Currency.usd.code)
        receipt.categoryRaw = category(string(document["category"]))
        receipt.paymentMethodRaw = paymentMethod(string(document["paymentType"]))
        // Android stores the discount already converted to money.
        let discount = decimal(document["discount"])
        receipt.discountTypeRaw = discount == .zero ? DiscountType.none.rawValue : DiscountType.fixed.rawValue
        receipt.discountValue = discount
        receipt.taxPercent = decimal(document["taxPercent"])
        receipt.cashGiven = decimal(document["cashGiven"])
        receipt.extraFees = decimal(document["extraFees"])
        receipt.taxBreakdownJSON = document["taxBreakdownJson"] as? String ?? "[]"

        receipt.note = string(document["notesPage1"])
        receipt.notesPageTwo = string(document["notesPage2"])
        receipt.issuedByName = string(document["issuerName"])
        receipt.issuedByEmail = string(document["issuerEmail"])
        receipt.isArchived = false
        receipt.memberID = nil
        receipt.markupJSON = markupJSON(fromAnnotations: document["annotationsJson"])
        receipt.splitJSON = (document["splitJson"] as? String).flatMap { $0.isEmpty ? nil : $0 }

        if let encoded = document["signatureBase64"] as? String, !encoded.isEmpty {
            receipt.signaturePNG = Data(base64Encoded: encoded)
        }

        receipt.orderedItems.forEach(context.delete)
        let rows = parseItems(document["itemsJson"])
        for (index, row) in rows.enumerated() {
            let item = CDReceiptItem(context: context)
            item.id = localID(forDocument: "v2.\(documentID)#\(index)")
            item.name = string(row["productName"])
            let qty = numberValue(row["qty"]) ?? 1
            let quantity = max(1, Int(qty.rounded()))
            item.quantity = Int32(quantity)
            // iOS keeps whole quantities and a unit price; divide the Android line total so both show the same figure.
            let lineTotal = NSDecimalNumber(string: String(qty * (numberValue(row["unitPrice"]) ?? 0)))
            item.unitPrice = (lineTotal == NSDecimalNumber.notANumber ? .zero : lineTotal).dividing(
                by: NSDecimalNumber(value: quantity),
                withBehavior: NSDecimalNumberHandler(
                    roundingMode: .plain, scale: 6, raiseOnExactness: false, raiseOnOverflow: false,
                    raiseOnUnderflow: false, raiseOnDivideByZero: false))
            item.sortIndex = Int32(index)
            item.receipt = receipt
        }
    }

    private static func parseItems(_ value: Any?) -> [[String: Any]] {
        guard let text = value as? String, let data = text.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return array
    }

    /// Android marks → iOS markup: text, tick and cross, plus pen and highlighter strokes.
    private static func markupJSON(fromAnnotations value: Any?) -> String? {
        guard let text = value as? String, let data = text.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var marks: [MemoMarkup.Mark] = []
        for object in array {
            let kind: MemoMarkup.Mark.Kind
            switch (object["kind"] as? String)?.uppercased() {
            case "TEXT": kind = .text
            case "CHECK": kind = .check
            case "CROSS": kind = .cross
            case "PEN": kind = .pen
            case "HIGHLIGHT": kind = .highlight
            default: continue
            }
            let page = max(1, Int(numberValue(object["page"]) ?? 1)) - 1
            var mark = MemoMarkup.Mark(pageIndex: page, x: numberValue(object["x"]) ?? 0,
                                       y: 1 - (numberValue(object["y"]) ?? 0), kind: kind,
                                       text: object["text"] as? String ?? "")
            // Android measures down from the top of the page; iOS marks use PDF coordinates (up from the bottom).
            if kind == .pen || kind == .highlight {
                let flat = (object["points"] as? [Any] ?? []).compactMap { numberValue($0) }
                guard flat.count >= 4 else { continue }
                mark.points = stride(from: 0, to: flat.count - 1, by: 2).flatMap { [flat[$0], 1 - flat[$0 + 1]] }
                mark.x = flat[0]
                mark.y = 1 - flat[1]
                mark.colourARGB = (object["colour"] as? NSNumber).map { UInt32(truncatingIfNeeded: $0.int64Value) }
                mark.strokeWidth = numberValue(object["width"])
            }
            marks.append(mark)
        }
        return MemoMarkup(marks: marks).encoded()
    }
}
