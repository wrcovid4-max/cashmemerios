import PDFKit
import UIKit

/// AirPrint for a memo — the iOS counterpart of Android's Print action. Prints the same PDF the
/// share sheet exports, with the receipt's markup (ticks, crosses, notes) burned in, so the paper
/// copy matches what is on screen.
@MainActor
enum MemoPrinter {
    /// Presents the system print dialog. Returns false when the PDF could not be produced.
    @discardableResult
    static func print(memo: MemoSnapshot, markup: MemoMarkup, language: AppLanguage, jobName: String) -> Bool {
        guard let data = MemoExporter.pdfData(for: memo, language: language) else { return false }

        var printable: Data = data
        if !markup.isEmpty, let document = PDFDocument(data: data) {
            markup.apply(to: document)
            printable = document.dataRepresentation() ?? data
        }

        guard UIPrintInteractionController.isPrintingAvailable else { return false }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = printable
        controller.present(animated: true, completionHandler: nil)
        return true
    }
}
