import MessageUI
import UIKit

/// Runs the Auto-Print and Auto-Send settings after a receipt is generated — the iOS counterpart of
/// Android's `ReceiptDelivery`.
///
/// iOS shows its own UI for mail, messages and printing, so sending is never silent (Android's isn't
/// either: the share chooser is shown). Printing is silent only when a printer was chosen in Settings;
/// otherwise the system print dialog opens.
@MainActor
final class ReceiptDelivery: NSObject, MFMailComposeViewControllerDelegate, MFMessageComposeViewControllerDelegate {
    private static let shared = ReceiptDelivery()

    static func deliver(receipt: CDReceipt, settings: AppSettings) {
        guard settings.autoPrint || settings.autoSend else { return }
        let memo = MemoSnapshot(receipt: receipt)
        let markup = MemoMarkup.decode(receipt.markupJSON)

        let send: () -> Void = {
            guard settings.autoSend else { return }
            // Let the "receipt generated" sheet finish presenting first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                shared.send(memo: memo, markup: markup, settings: settings)
            }
        }

        if settings.autoPrint {
            let printer = settings.autoPrinterURLString.flatMap(URL.init(string:))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let started = MemoPrinter.print(
                    memo: memo, markup: markup, language: settings.language,
                    jobName: memo.headerSubtitle.isEmpty ? memo.number : memo.headerSubtitle,
                    printerURL: printer, completion: send)
                if !started { send() }
            }
        } else {
            send()
        }
    }

    // MARK: Send

    private func send(memo: MemoSnapshot, markup: MemoMarkup, settings: AppSettings) {
        let email = memo.customerEmail.trimmingCharacters(in: .whitespaces)
        let phone = memo.customerPhone.trimmingCharacters(in: .whitespaces)
        // Nothing to send to is not a failure worth shouting about.
        guard !email.isEmpty || !phone.isEmpty, let top = Self.topViewController() else { return }

        let pdf = MemoPrinter.pdfData(memo: memo, markup: markup, language: settings.language)
        let store = memo.storeName.isEmpty ? "Cash Memer" : memo.storeName
        let total = CurrencyFormatter.string(memo.totals.grandTotal, currency: memo.currency)
        let summary = "Receipt \(memo.number) – \(store) – \(total)"

        if !email.isEmpty, MFMailComposeViewController.canSendMail() {
            let mail = MFMailComposeViewController()
            mail.mailComposeDelegate = self
            mail.setToRecipients([email])
            mail.setSubject("Receipt – \(store)")
            mail.setMessageBody(summary, isHTML: false)
            if let pdf { mail.addAttachmentData(pdf, mimeType: "application/pdf", fileName: "Receipt-\(memo.number).pdf") }
            top.present(mail, animated: true)
        } else if !phone.isEmpty, MFMessageComposeViewController.canSendText() {
            let message = MFMessageComposeViewController()
            message.messageComposeDelegate = self
            message.recipients = [phone]
            message.body = summary
            if let pdf, MFMessageComposeViewController.canSendAttachments() {
                message.addAttachmentData(pdf, typeIdentifier: "com.adobe.pdf", filename: "Receipt-\(memo.number).pdf")
            }
            top.present(message, animated: true)
        } else if let pdf {
            // No Mail account or messaging on this device: fall back to the share sheet.
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Receipt-\(memo.number).pdf")
            try? pdf.write(to: url, options: .atomic)
            top.present(UIActivityViewController(activityItems: [url, summary], applicationActivities: nil), animated: true)
        }
    }

    nonisolated func mailComposeController(_ controller: MFMailComposeViewController,
                                           didFinishWith result: MFMailComposeResult, error: Error?) {
        Task { @MainActor in controller.dismiss(animated: true) }
    }

    nonisolated func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                                  didFinishWith result: MessageComposeResult) {
        Task { @MainActor in controller.dismiss(animated: true) }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
