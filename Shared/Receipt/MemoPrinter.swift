import LanguageKit
import PDFKit
import UIKit

/// AirPrint for a memo — the iOS counterpart of Android's Print action. Prints the same PDF the
/// share sheet exports, with the receipt's markup (ticks, crosses, notes, pen strokes) burned in, so the
/// paper copy matches what is on screen.
@MainActor
enum MemoPrinter {
    /// The memo as a PDF with its markup applied.
    static func pdfData(memo: MemoSnapshot, markup: MemoMarkup, language: AppLanguage) -> Data? {
        guard let data = MemoExporter.pdfData(for: memo, language: language) else { return nil }
        guard !markup.isEmpty, let document = PDFDocument(data: data) else { return data }
        markup.apply(to: document)
        return document.dataRepresentation() ?? data
    }

    /// Prints the memo. With `printerURL` (a printer chosen in Settings) it prints straight to that printer
    /// with no dialog; otherwise the system print dialog opens. `completion` runs when printing finishes or
    /// is cancelled. Returns false when the PDF could not be produced or printing isn't available.
    @discardableResult
    static func print(
        memo: MemoSnapshot,
        markup: MemoMarkup,
        language: AppLanguage,
        jobName: String,
        printerURL: URL? = nil,
        completion: (() -> Void)? = nil
    ) -> Bool {
        guard UIPrintInteractionController.isPrintingAvailable,
              let data = pdfData(memo: memo, markup: markup, language: language) else { return false }

        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = data

        if let printerURL {
            controller.print(to: UIPrinter(url: printerURL)) { _, _, _ in completion?() }
        } else {
            controller.present(animated: true) { _, _, _ in completion?() }
        }
        return true
    }

    /// Lets the user pick the printer used by Auto-Print. Calls `onPick` with the chosen printer's URL.
    static func choosePrinter(onPick: @escaping (URL) -> Void) {
        let picker = UIPrinterPickerController(initiallySelectedPrinter: nil)
        picker.present(animated: true) { controller, userDidSelect, _ in
            if userDidSelect, let printer = controller.selectedPrinter { onPick(printer.url) }
        }
    }
}
