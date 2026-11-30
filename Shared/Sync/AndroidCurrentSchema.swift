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
        document["memberUuid"] != nil || (!(document["id"] is String) && document["name"] != nil)
    }

    static func localID(documentID: String, document: [String: Any]) -> UUID {
        if let text = document["memberUuid"] as? String, let id = UUID(uuidString: text) { return id }
        if let text = document["syncId"] as? String, let id = UUID(uuidString: text) { return id }
        return AndroidReceiptDocument.localID(forDocument: "member.\(documentID)")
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
        member.updatedAt = AndroidReceiptDocument.date(document["updatedAt"]) ?? created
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
        product.updatedAt = AndroidReceiptDocument.date(document["updatedAt"])
            ?? AndroidReceiptDocument.date(document["lastUpdated"])
            ?? AndroidReceiptDocument.date(document["createdAt"]) ?? Date()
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
        // Android stamps every save; keep its stamp so "which copy is newer" survives a round trip.
        receipt.updatedAt = date(document["updatedAt"]) ?? created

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
        receipt.memberID = (document["memberID"] as? String).flatMap(UUID.init(uuidString:))
            ?? (document["memberUuid"] as? String).flatMap(UUID.init(uuidString:))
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

// MARK: - Writing receipts the current Android app can read

extension AndroidReceiptDocument {
    private static let androidCategories: [String: String] = [
        "shopping": "SHOPPING", "groceries": "GROCERIES", "food": "FOOD", "fuel": "FUEL",
        "utilities": "UTILITIES", "services": "SERVICES", "health": "MEDICAL",
        "travel": "TRAVEL", "education": "EDUCATION", "other": "OTHER"
    ]
    private static let androidPayments: [String: String] = [
        "cash": "CASH", "card": "CARD", "bankTransfer": "BANK_TRANSFER", "mobileWallet": "MOBILE_WALLET",
        "applePay": "APPLE_PAY", "googleWallet": "GOOGLE_WALLET", "googlePay": "GOOGLE_PAY",
        "klarna": "KLARNA", "payPak": "PAY_PAK", "easypaisa": "EASYPAISA", "jazzcash": "JAZZCASH", "credit": "CREDIT"
    ]

    /// The numeric document id the Android app files this receipt under. A receipt that came from Android
    /// keeps its id. One made on iOS gets a stable 9-digit id derived from its UUID, far above the small
    /// sequential ids Android hands out, so the two can't collide in practice.
    static func currentID(for receipt: CDReceipt) -> Int64 {
        if let remote = receipt.remoteDocID, remote.hasPrefix(currentPrefix),
           let id = Int64(remote.dropFirst(currentPrefix.count)) { return id }
        var hash: UInt64 = 0xcbf29ce484222325            // FNV-1a over the UUID text
        for byte in receipt.id.uuidString.utf8 { hash ^= UInt64(byte); hash = hash &* 0x100000001b3 }
        return Int64(100_000_000 + hash % 900_000_000)
    }

    /// The fields of Android's `receipts/{id}` document. Written with merge, so anything Android keeps that
    /// iOS doesn't know about is left alone. `includeClassification` is false for receipts that came from
    /// Android: iOS has fewer categories and payment types, and writing its nearest match back would
    /// quietly downgrade Android's own.
    static func currentFields(for receipt: CDReceipt, includeClassification: Bool) -> [String: Any] {
        let totals = receipt.totals
        func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
        func number(_ value: Decimal) -> Double { NSDecimalNumber(decimal: value).doubleValue }
        func orNull(_ value: Any?) -> Any { value ?? NSNull() }

        let items: [[String: Any]] = receipt.orderedItems.map {
            ["productName": $0.name, "qty": Double($0.quantity), "unitPrice": number($0.unitPrice as Decimal)]
        }
        var fields: [String: Any] = [
            "id": currentID(for: receipt),
            "uuid": receipt.id.uuidString,
            "createdAt": ms(receipt.createdAt),
            "updatedAt": ms(receipt.updatedAt ?? receipt.createdAt),
            "placeName": receipt.storeName.isEmpty ? receipt.title : receipt.storeName,
            "locationAddress": receipt.address,
            "latitude": orNull(receipt.latitude),
            "longitude": orNull(receipt.longitude),
            "customerName": receipt.customerName,
            "customerPhone": receipt.customerPhone,
            "customerEmail": receipt.customerEmail,
            "memberID": orNull(receipt.memberID?.uuidString),
            "currencyCode": receipt.currencyCode,
            "subtotal": number(totals.subtotal),
            "discount": number(totals.discount),
            "taxPercent": number(receipt.taxPercent as Decimal),
            "total": number(totals.grandTotal),
            "cashGiven": number(totals.cashGiven),
            "extraFees": number(totals.extraFees),
            "taxBreakdownJson": receipt.taxBreakdownJSON,
            "notesPage1": receipt.note,
            "notesPage2": receipt.notesPageTwo,
            "issuerName": receipt.issuedByName,
            "issuerEmail": receipt.issuedByEmail,
            "signatureBase64": orNull(receipt.signaturePNG?.base64EncodedString()),
            "itemsJson": jsonString(items) ?? "[]",
            "annotationsJson": annotationsJSON(from: receipt.markupJSON),
            "splitJson": receipt.splitJSON ?? ""
        ]
        if includeClassification {
            fields["category"] = androidCategories[receipt.categoryRaw] ?? "OTHER"
            fields["paymentType"] = androidPayments[receipt.paymentMethodRaw] ?? "CASH"
        }
        return fields
    }

    private static func jsonString(_ value: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// iOS markup → Android's `annotationsJson` (the inverse of `markupJSON(fromAnnotations:)`).
    private static func annotationsJSON(from markupJSON: String?) -> String {
        let marks = MemoMarkup.decode(markupJSON).marks
        let array: [[String: Any]] = marks.map { mark in
            var object: [String: Any] = [
                "kind": mark.kind.rawValue.uppercased(),
                "page": mark.pageIndex + 1,
                "x": mark.x,
                "y": 1 - mark.y,
                "text": mark.text
            ]
            if let points = mark.points {
                object["points"] = stride(from: 0, to: points.count - 1, by: 2).flatMap { [points[$0], 1 - points[$0 + 1]] }
            }
            if let colour = mark.colourARGB { object["colour"] = Int32(bitPattern: colour) }
            if let width = mark.strokeWidth { object["width"] = width }
            return object
        }
        return jsonString(array) ?? "[]"
    }
}
