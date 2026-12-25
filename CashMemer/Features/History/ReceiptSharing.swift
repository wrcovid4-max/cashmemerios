import AppIntents
import CoreTransferable

/// Lets Siri pass a receipt to other apps as text.
extension ReceiptEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { "Receipt \($0.number), \($0.store): \($0.currencyCode) \($0.total)" })
    }
}
