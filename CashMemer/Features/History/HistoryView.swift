import CoreData
import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var navigation: AppNavigation
    @Environment(\.managedObjectContext) private var context
    @Environment(\.appLanguage) private var language
    @ObservedObject private var pins = PinnedReceipts.shared

    @State private var search = ""
    @State private var showsArchived = false
    @State private var selected: CDReceipt?
    @State private var isShowingDetail = false

    // Date filter, multi-select and bulk actions (same as the Android History tab).
    @State private var startDate: Date?
    @State private var endDate: Date?
    @State private var showsFilters = false
    @State private var isSelecting = false
    @State private var selection = Set<UUID>()
    @State private var confirmDelete = false
    @State private var shareURL: URL?
    @State private var isSharing = false

    var body: some View {
        VStack(spacing: 0) {
            if !showsArchived && !isSelecting { WeeklySummaryCard() }
            if showsFilters { filterBar }
            ReceiptList(
                request: request(), pins: pins, isSelecting: isSelecting, selection: selection,
                onSelect: open, onAction: handle, onToggleSelect: toggleSelection
            )
            if isSelecting { selectionBar }
        }
        .background(Theme.background)
        .searchable(text: $search, prompt: L10n.string(.searchReceipts, language: language))
        .navigationTitle(L10n.string(showsArchived ? .archive : .history, language: language))
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    isSelecting.toggle()
                    selection.removeAll()
                } label: {
                    Text(L10n.string(isSelecting ? .done : .selectMode, language: language))
                }
                Button {
                    withAnimation { showsFilters.toggle() }
                } label: {
                    Image(systemName: (startDate != nil || endDate != nil) ? "calendar.badge.clock" : "calendar")
                }
                .accessibilityLabel(L10n.string(.dateFilter, language: language))
                Button {
                    showsArchived.toggle()
                } label: {
                    Image(systemName: showsArchived ? "tray.full" : "archivebox")
                }
                .accessibilityLabel(L10n.string(.archive, language: language))
            }
        }
        .navigationDestination(isPresented: $isShowingDetail) {
            if let selected = selected {
                ReceiptDetailView(receipt: selected)
            }
        }
        .sheet(isPresented: $isSharing) {
            if let shareURL = shareURL { ShareSheet(items: [shareURL]) }
        }
        .alert(L10n.string(.confirmDeleteSelected, language: language), isPresented: $confirmDelete) {
            Button(L10n.string(.delete, language: language), role: .destructive) { deleteSelected() }
            Button(L10n.string(.cancel, language: language), role: .cancel) {}
        }
        // A Spotlight result or Siri shortcut can ask for one specific receipt.
        .onChange(of: navigation.pendingReceiptID) { id in
            guard let id = id else { return }
            openReceipt(id: id)
            navigation.pendingReceiptID = nil
        }
        .onAppear {
            if let id = navigation.pendingReceiptID {
                openReceipt(id: id)
                navigation.pendingReceiptID = nil
            }
        }
    }

    // MARK: - Filtering

    private func request() -> NSFetchRequest<CDReceipt> {
        let fetch = showsArchived ? CDReceipt.archivedRequest() : CDReceipt.activeRequest(search: search)
        var parts: [NSPredicate] = []
        if let base = fetch.predicate { parts.append(base) }
        if let start = startDate {
            parts.append(NSPredicate(format: "createdAt >= %@", Calendar.current.startOfDay(for: start) as NSDate))
        }
        if let end = endDate, let next = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: end)) {
            parts.append(NSPredicate(format: "createdAt < %@", next as NSDate))
        }
        if parts.count > 1 { fetch.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: parts) }
        return fetch
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            dateRow(.startDate, value: $startDate)
            dateRow(.endDate, value: $endDate)
            if startDate != nil || endDate != nil {
                Button(L10n.string(.clearDates, language: language)) {
                    startDate = nil
                    endDate = nil
                }
                .font(.footnote)
            }
        }
        .padding(Theme.Spacing.m)
        .background(Theme.card)
    }

    private func dateRow(_ key: L10n.Key, value: Binding<Date?>) -> some View {
        HStack {
            Toggle(L10n.string(key, language: language), isOn: Binding(
                get: { value.wrappedValue != nil },
                set: { value.wrappedValue = $0 ? Date() : nil }
            ))
            if let date = value.wrappedValue {
                DatePicker("", selection: Binding(get: { date }, set: { value.wrappedValue = $0 }), displayedComponents: .date)
                    .labelsHidden()
            }
        }
    }

    // MARK: - Selection and bulk actions

    private func toggleSelection(_ receipt: CDReceipt) {
        if selection.contains(receipt.id) { selection.remove(receipt.id) } else { selection.insert(receipt.id) }
    }

    private func selectedReceipts() -> [CDReceipt] {
        guard !selection.isEmpty else { return [] }
        let fetch = request()
        let all = (try? context.fetch(fetch)) ?? []
        return all.filter { selection.contains($0.id) }
    }

    private var selectionBar: some View {
        HStack(spacing: Theme.Spacing.l) {
            Button(L10n.string(.selectAll, language: language)) {
                let all = (try? context.fetch(request())) ?? []
                selection = Set(all.map { $0.id })
            }
            Spacer()
            Button {
                let list = selectedReceipts()
                guard let document = BulkOutput.document(for: list, settings: settings),
                      let url = BulkOutput.shareFile(document) else { return }
                shareURL = url
                isSharing = true
            } label: { Image(systemName: "square.and.arrow.up") }
            .accessibilityLabel(L10n.string(.shareSelected, language: language))
            .disabled(selection.isEmpty)
            Button {
                if let document = BulkOutput.document(for: selectedReceipts(), settings: settings) {
                    BulkOutput.print(document, jobName: "Cash Memer")
                }
            } label: { Image(systemName: "printer") }
            .accessibilityLabel(L10n.string(.printSelected, language: language))
            .disabled(selection.isEmpty)
            Button(role: .destructive) {
                confirmDelete = true
            } label: { Image(systemName: "trash") }
            .accessibilityLabel(L10n.string(.deleteSelected, language: language))
            .disabled(selection.isEmpty)
        }
        .padding(Theme.Spacing.l)
        .background(Theme.card)
    }

    private func deleteSelected() {
        for receipt in selectedReceipts() { context.delete(receipt) }
        try? context.save()
        selection.removeAll()
        isSelecting = false
    }

    // MARK: - Opening and row actions

    private func open(_ receipt: CDReceipt) {
        selected = receipt
        isShowingDetail = true
    }

    private func openReceipt(id: UUID) {
        let request = CDReceipt.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        if let match = try? context.fetch(request).first {
            open(match)
        }
    }

    private func handle(_ action: ReceiptAction, _ receipt: CDReceipt) {
        switch action {
        case .archive:
            receipt.isArchived.toggle()
        case .delete:
            context.delete(receipt)
        case .duplicate:
            duplicate(receipt)
        case .pin:
            pins.toggle(receipt.id)
        }
        try? context.save()
    }

    /// Copies a memo as a fresh draft — the common case of a repeat sale to the
    /// same customer, with a new number and today's date.
    private func duplicate(_ receipt: CDReceipt) {
        let copy = CDReceipt(context: context)
        copy.id = UUID()
        copy.number = CDReceipt.nextNumber(in: context)
        copy.createdAt = Date()
        copy.title = receipt.title
        copy.storeName = receipt.storeName
        copy.address = receipt.address
        copy.latitude = receipt.latitude
        copy.longitude = receipt.longitude
        copy.memberID = receipt.memberID
        copy.customerName = receipt.customerName
        copy.customerPhone = receipt.customerPhone
        copy.customerEmail = receipt.customerEmail
        copy.customerAddress = receipt.customerAddress
        copy.currencyCode = receipt.currencyCode
        copy.categoryRaw = receipt.categoryRaw
        copy.paymentMethodRaw = receipt.paymentMethodRaw
        copy.discountTypeRaw = receipt.discountTypeRaw
        copy.discountValue = receipt.discountValue
        copy.taxPercent = receipt.taxPercent
        copy.cashGiven = receipt.cashGiven
        copy.note = receipt.note
        copy.notesPageTwo = receipt.notesPageTwo
        copy.signaturePNG = receipt.signaturePNG
        copy.isArchived = false
        copy.issuedByName = receipt.issuedByName
        copy.issuedByEmail = receipt.issuedByEmail

        for item in receipt.orderedItems {
            let line = CDReceiptItem(context: context)
            line.id = UUID()
            line.name = item.name
            line.quantity = item.quantity
            line.unitPrice = item.unitPrice
            line.sortIndex = item.sortIndex
            line.receipt = copy
        }
    }
}

enum ReceiptAction {
    case archive, delete, duplicate, pin
}

/// Wraps `@FetchRequest` so the caller can swap predicates by re-initialising. Pinned receipts float to the top.
private struct ReceiptList: View {
    @FetchRequest private var receipts: FetchedResults<CDReceipt>
    private let pins: PinnedReceipts
    private let isSelecting: Bool
    private let selection: Set<UUID>
    private let onSelect: (CDReceipt) -> Void
    private let onAction: (ReceiptAction, CDReceipt) -> Void
    private let onToggleSelect: (CDReceipt) -> Void

    @Environment(\.appLanguage) private var language

    init(
        request: NSFetchRequest<CDReceipt>,
        pins: PinnedReceipts,
        isSelecting: Bool,
        selection: Set<UUID>,
        onSelect: @escaping (CDReceipt) -> Void,
        onAction: @escaping (ReceiptAction, CDReceipt) -> Void,
        onToggleSelect: @escaping (CDReceipt) -> Void
    ) {
        _receipts = FetchRequest(fetchRequest: request, animation: .default)
        self.pins = pins
        self.isSelecting = isSelecting
        self.selection = selection
        self.onSelect = onSelect
        self.onAction = onAction
        self.onToggleSelect = onToggleSelect
    }

    private var ordered: [CDReceipt] {
        let all = Array(receipts)
        return all.filter { pins.isPinned($0.id) } + all.filter { !pins.isPinned($0.id) }
    }

    var body: some View {
        if receipts.isEmpty {
            EmptyStateView(
                systemImage: "doc.text.magnifyingglass",
                titleKey: .noReceiptsYet,
                messageKey: .noReceiptsHint
            )
        } else {
            List {
                ForEach(ordered) { receipt in
                    Button {
                        if isSelecting { onToggleSelect(receipt) } else { onSelect(receipt) }
                    } label: {
                        HStack(spacing: Theme.Spacing.s) {
                            if isSelecting {
                                Image(systemName: selection.contains(receipt.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selection.contains(receipt.id) ? Theme.brand : Theme.textTertiary)
                            } else if pins.isPinned(receipt.id) {
                                Image(systemName: "pin.fill").font(.caption).foregroundColor(Theme.brand)
                            }
                            ReceiptRow(receipt: receipt)
                        }
                    }
                    .buttonStyle(.plain)
                    .draggable("\(receipt.number) · \(receipt.storeName)")
                    .hoverEffect()
                    .contextMenu {
                        Button("Copy receipt number", systemImage: "doc.on.doc") { UIPasteboard.general.string = receipt.number }
                    }
                    .listRowBackground(Theme.card)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            onAction(.delete, receipt)
                        } label: {
                            Label(L10n.string(.delete, language: language), systemImage: "trash")
                        }
                        Button {
                            onAction(.archive, receipt)
                        } label: {
                            Label(
                                L10n.string(receipt.isArchived ? .unarchive : .archive, language: language),
                                systemImage: receipt.isArchived ? "tray.and.arrow.up" : "archivebox"
                            )
                        }
                        .tint(Theme.brand)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            onAction(.duplicate, receipt)
                        } label: {
                            Label(L10n.string(.duplicate, language: language), systemImage: "doc.on.doc")
                        }
                        .tint(Theme.warning)
                        Button {
                            onAction(.pin, receipt)
                        } label: {
                            Label(L10n.string(pins.isPinned(receipt.id) ? .unpinReceipt : .pinReceipt, language: language), systemImage: pins.isPinned(receipt.id) ? "pin.slash" : "pin")
                        }
                        .tint(Theme.brandDeep)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
        }
    }
}

struct ReceiptRow: View {
    @ObservedObject var receipt: CDReceipt

    @Environment(\.appLanguage) private var language

    private var title: String {
        let store = receipt.storeName.isEmpty ? receipt.title : receipt.storeName
        return store.isEmpty ? "#\(receipt.number)" : store
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.brandSoft)
                    .frame(width: 38, height: 38)
                Image(systemName: receipt.category.systemImage)
                    .foregroundColor(Theme.brandDeep)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(receipt.number) · \(receipt.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Theme.Spacing.s)

            VStack(alignment: .trailing, spacing: 2) {
                Text(CurrencyFormatter.string(receipt.totals.grandTotal, currency: receipt.currency))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundColor(Theme.textPrimary)
                Text(L10n.string(receipt.paymentMethod.key, language: language))
                    .font(.caption2)
                    .foregroundColor(Theme.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let titleKey: L10n.Key
    let messageKey: L10n.Key

    @Environment(\.appLanguage) private var language

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(systemName: systemImage)
                .font(.system(size: 42))
                .foregroundColor(Theme.textTertiary)
            Text(L10n.string(titleKey, language: language))
                .font(.headline)
                .foregroundColor(Theme.textPrimary)
            Text(L10n.string(messageKey, language: language))
                .font(.subheadline)
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}
