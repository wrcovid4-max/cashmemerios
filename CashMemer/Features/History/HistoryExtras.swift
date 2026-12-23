import CoreData
import PDFKit
import SwiftUI
import UIKit

/// Receipts pinned to the top of History. Stored on this device (App Group defaults), so pins don't need a database migration.
final class PinnedReceipts: ObservableObject {
    static let shared = PinnedReceipts()

    @Published private(set) var ids: Set<UUID>
    private let key = "history.pinnedReceipts"
    private let defaults: UserDefaults

    private init() {
        defaults = UserDefaults(suiteName: AppSettings.appGroupID) ?? .standard
        ids = Set((defaults.stringArray(forKey: key) ?? []).compactMap { UUID(uuidString: $0) })
    }

    func isPinned(_ id: UUID) -> Bool { ids.contains(id) }

    func toggle(_ id: UUID) {
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
        defaults.set(ids.map { $0.uuidString }, forKey: key)
    }
}

/// Builds one PDF from several receipts (honouring Settings → Mass Print Option) for bulk share and bulk print.
enum BulkOutput {
    @MainActor
    static func document(for receipts: [CDReceipt], settings: AppSettings) -> PDFDocument? {
        let merged = PDFDocument()
        for receipt in receipts {
            let memo = MemoSnapshot(receipt: receipt)
            guard let data = MemoExporter.pdfData(for: memo, language: settings.language),
                  let source = PDFDocument(data: data) else { continue }
            for index in 0..<source.pageCount {
                let keep: Bool
                switch settings.massPrint {
                case .both: keep = true
                case .page1: keep = index == 0
                case .page2: keep = index == 1
                }
                if keep, let page = source.page(at: index) {
                    merged.insert(page, at: merged.pageCount)
                }
            }
        }
        return merged.pageCount > 0 ? merged : nil
    }

    static func shareFile(_ document: PDFDocument) -> URL? {
        guard let data = document.dataRepresentation() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("CashMemer-Receipts.pdf")
        do { try data.write(to: url, options: .atomic); return url } catch { return nil }
    }

    static func print(_ document: PDFDocument, jobName: String) {
        guard UIPrintInteractionController.isPrintingAvailable, let data = document.dataRepresentation() else { return }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobName
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = data
        controller.present(animated: true, completionHandler: nil)
    }
}

enum WeeklyInsight {
    static func generate(prompt: String) async throws -> String {
        let body: [String: Any] = ["contents": [["role": "user", "parts": [["text": prompt]]]]]
        let reply = try await GeminiChat.generate(body)
        guard let candidates = reply["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.compactMap({ $0["text"] as? String }).first else { throw AskAIError.failed }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Last seven days at a glance: spend, receipts, average, tax, discounts and top customer, plus an optional AI sentence.
struct WeeklySummaryCard: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.appLanguage) private var language
    @FetchRequest private var week: FetchedResults<CDReceipt>

    @State private var expanded = false
    @State private var insight: String?
    @State private var isLoading = false
    @State private var failed = false

    init() {
        let now = Date()
        let start = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        _week = FetchRequest(fetchRequest: CDReceipt.request(in: start..<now.addingTimeInterval(86_400)))
    }

    private struct Stats {
        var spend: Decimal = 0
        var count = 0
        var average: Decimal = 0
        var tax: Decimal = 0
        var discount: Decimal = 0
        var topCustomer = "—"
    }

    private var stats: Stats {
        var result = Stats()
        var byCustomer: [String: Decimal] = [:]
        for receipt in week {
            let totals = receipt.totals
            result.spend += totals.grandTotal
            result.tax += totals.tax
            result.discount += totals.discount
            result.count += 1
            if !receipt.customerName.isEmpty { byCustomer[receipt.customerName, default: 0] += totals.grandTotal }
        }
        if result.count > 0 { result.average = (result.spend / Decimal(result.count)).rounded(2) }
        if let top = byCustomer.max(by: { $0.value < $1.value }) { result.topCustomer = top.key }
        return result
    }

    private func money(_ value: Decimal) -> String {
        CurrencyFormatter.string(value, currency: settings.defaultCurrency)
    }

    var body: some View {
        let s = stats
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Button {
                withAnimation { expanded.toggle() }
            } label: {
                HStack {
                    Label(L10n.string(.weeklySummary, language: language), systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Theme.heading)
                    Spacer()
                    Text("\(money(s.spend)) · \(s.count)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(Theme.textSecondary)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Theme.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: Theme.Spacing.m) {
                    stat(.totalSpend, money(s.spend))
                    stat(.transactionsShort, "\(s.count)")
                    stat(.avgValue, money(s.average))
                    stat(.topCustomer, s.topCustomer)
                    stat(.totalTax, money(s.tax))
                    stat(.totalDiscount, money(s.discount))
                }
                if let insight = insight {
                    Text(insight).font(.footnote).foregroundColor(Theme.textPrimary)
                }
                if failed {
                    Text(AskAIError.failed.errorDescription ?? "").font(.caption).foregroundColor(Theme.destructive)
                }
                Button {
                    generate(s)
                } label: {
                    if isLoading {
                        ProgressView()
                    } else {
                        Text(L10n.string(insight == nil ? .generateInsight : .regenerateInsight, language: language))
                    }
                }
                .disabled(isLoading || s.count == 0)
            }
        }
        .padding(Theme.Spacing.m)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.top, Theme.Spacing.s)
    }

    private func stat(_ key: L10n.Key, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(L10n.string(key, language: language)).font(.caption2).foregroundColor(Theme.textSecondary)
            Text(value).font(.footnote.weight(.semibold).monospacedDigit()).foregroundColor(Theme.textPrimary).lineLimit(1)
        }
    }

    private func generate(_ s: Stats) {
        isLoading = true
        failed = false
        let prompt = "In two short sentences, summarise this week's sales for a small shop owner. Total \(money(s.spend)) from \(s.count) receipts, average \(money(s.average)), tax \(money(s.tax)), discounts \(money(s.discount)), top customer \(s.topCustomer)."
        Task {
            do {
                let text = try await WeeklyInsight.generate(prompt: prompt)
                await MainActor.run { insight = text; isLoading = false }
            } catch {
                await MainActor.run { failed = true; isLoading = false }
            }
        }
    }
}
