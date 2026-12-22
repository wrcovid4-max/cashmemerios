import CoreData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var lock: AppLockService
    @Environment(\.managedObjectContext) private var context
    @Environment(\.appLanguage) private var language
    /// The language the user picked, waiting for confirmation.

    @State private var isShowingSignature = false
    @State private var isConfirmingDeleteAll = false
    @State private var newPasscode = ""
    @State private var confirmPasscode = ""
    @State private var passcodeError: String?
    @State private var customCode = ""
    @State private var customSymbol = ""
    @State private var customName = ""
    @State private var backupURL: URL?
    @State private var isSharingBackup = false
    @State private var isImportingBackup = false
    @State private var showRestoreResult = false
    @State private var restoreMessage = ""
    @State private var isChoosingBackupFolder = false
    /// The shared folder picker serves two settings; this says which one asked.
    @State private var chooseForDownload = false

    var body: some View {
        Form {
                AppleAccountSection()
            // Grouped because a ViewBuilder accepts at most 10 children, and
            // exceeding it fails to type-check with a misleading error about
            // FormStyleConfiguration.
            Group {
                appearanceSection
                securitySection
                passcodeSection
                signatureSection
                scanningSection
                deliverySection
                downloadSection
                androidSyncSection
                footersSection
            }
            Group {
                customCurrencySection
                googleSection
                backupSection
                dataSection
                printOptionsSection
                exploreSection
                supportLegalSection
                informationSection
                deviceCompatibilitySection
                contactSection
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(L10n.string(.settings, language: language))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingSignature) { signatureSheet }
        .sheet(isPresented: $isSharingBackup) {
            if let backupURL = backupURL { ShareSheet(items: [backupURL]) }
        }
        .alert(
            L10n.string(.deleteAllReceipts, language: language),
            isPresented: $isConfirmingDeleteAll
        ) {
            Button(L10n.string(.cancel, language: language), role: .cancel) {}
            Button(L10n.string(.delete, language: language), role: .destructive, action: deleteAllReceipts)
        } message: {
            Text(L10n.string(.deleteAllConfirm, language: language))
        }
    }

    // MARK: - Sections

    private var appearanceSection: some View {
        Section(L10n.string(.appearance, language: language)) {
            Picker(L10n.string(.theme, language: language), selection: $settings.theme) {
                ForEach(AppTheme.allCases) { theme in
                    Text(L10n.string(theme.key, language: language)).tag(theme)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.string(.accentColor, language: language))
                HStack(spacing: 12) {
                    ForEach(AccentTheme.allCases) { accent in
                        let selected = settings.accent == accent
                        Button {
                            settings.accent = accent
                        } label: {
                            ZStack {
                                Circle().fill(accent.swatch).frame(width: 36, height: 36)
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(accent.onSwatch)
                                }
                            }
                            .overlay(Circle().stroke(selected ? Theme.textPrimary : Theme.separator, lineWidth: selected ? 3 : 1))
                            .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(L10n.string(accent.key, language: language)))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .padding(.vertical, 4)

            Picker(L10n.string(.currency, language: language), selection: $settings.defaultCurrencyCode) {
                ForEach(settings.availableCurrencies) { currency in
                    Text(currency.pickerLabel).tag(currency.code)
                }
            }
        }
    }

    /// Which pages bulk print and bulk share include (Page 1, Page 2 or both), as on Android.
    private var printOptionsSection: some View {
        Section(L10n.string(.printOptions, language: language)) {
            Picker(L10n.string(.massPrintOption, language: language), selection: $settings.massPrint) {
                ForEach(MassPrintOption.allCases) { option in
                    Text(L10n.string(option.key, language: language)).tag(option)
                }
            }

            Picker("Price unit", selection: $settings.priceUnit) {
                ForEach(PriceUnit.allCases) { unit in
                    Text(unit.displayName).tag(unit)
                }
            }
            Toggle("Show Page 1 in receipt viewer", isOn: $settings.showPage1)
                .tint(Theme.brand)
                .disabled(!settings.showPage2)
            Toggle("Show Page 2 in receipt viewer", isOn: $settings.showPage2)
                .tint(Theme.brand)
                .disabled(!settings.showPage1)
        }
    }

    private var securitySection: some View {
        Section {
            Toggle(isOn: $settings.appLockEnabled) {
                Text(L10n.string(.appLock, language: language))
            }
            .tint(Theme.brand)

            Toggle(isOn: $settings.biometricsEnabled) {
                Text(L10n.string(.biometrics, language: language))
            }
            .tint(Theme.brand)
            .disabled(!lock.isBiometryAvailable)
        } header: {
            Text(L10n.string(.security, language: language))
        } footer: {
            Text(L10n.string(.appLockHint, language: language))
        }
    }

    private var passcodeSection: some View {
        Section {
            SecureField(L10n.string(.enterNewPasscode, language: language), text: $newPasscode)
                .keyboardType(.numberPad)
            SecureField(L10n.string(.confirmNewPasscode, language: language), text: $confirmPasscode)
                .keyboardType(.numberPad)

            if let passcodeError = passcodeError {
                Text(passcodeError)
                    .font(.caption)
                    .foregroundColor(Theme.destructive)
            }

            HStack(spacing: Theme.Spacing.m) {
                Button(L10n.string(.cancel, language: language)) {
                    newPasscode = ""
                    confirmPasscode = ""
                    passcodeError = nil
                }
                .buttonStyle(.bordered)

                Spacer()

                Button(L10n.string(.update, language: language), action: updatePasscode)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.brand)
                    .disabled(newPasscode.isEmpty)
            }

            if lock.hasCustomPasscode {
                Button(role: .destructive) {
                    lock.removePasscode()
                } label: {
                    Text(L10n.string(.removePasscode, language: language))
                }
            }
        } header: {
            Text(L10n.string(.customPasscodeLock, language: language))
        } footer: {
            Text(L10n.string(.customPasscodeHint, language: language))
        }
    }

    private var scanningSection: some View {
        Section(L10n.string(.scanning, language: language)) {
            Toggle(isOn: $settings.showTaxBreakdown) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(L10n.string(.showTaxBreakdown, language: language))
                    InfoButton(
                        title: L10n.string(.showTaxBreakdown, language: language),
                        message: L10n.string(.infoShowTaxBreakdown, language: language)
                    )
                }
            }
            .tint(Theme.brand)
            Toggle(isOn: $settings.includeScanFees) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(L10n.string(.includeScanFees, language: language))
                    InfoButton(
                        title: L10n.string(.includeScanFees, language: language),
                        message: L10n.string(.infoIncludeScanFees, language: language)
                    )
                }
            }
            .tint(Theme.brand)
            Toggle(isOn: $settings.allowBulkOnCellular) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(L10n.string(.allowBulkCellular, language: language))
                    InfoButton(
                        title: L10n.string(.allowBulkCellular, language: language),
                        message: L10n.string(.infoAllowBulkCellular, language: language)
                    )
                }
            }
            .tint(Theme.brand)
        }
    }

    private var footersSection: some View {
        Section(L10n.string(.prefilledFooters, language: language)) {
            TextField(L10n.string(.footerOneDefault, language: language), text: $settings.footerOneDefault)
            Toggle(isOn: $settings.lockFooterOne) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(L10n.string(.lockFooterOne, language: language))
                    InfoButton(
                        title: L10n.string(.lockFooterOne, language: language),
                        message: L10n.string(.infoLockFooter, language: language)
                    )
                }
            }
            TextField(L10n.string(.footerTwoDefault, language: language), text: $settings.footerTwoDefault)
            Toggle(isOn: $settings.lockFooterTwo) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(L10n.string(.lockFooterTwo, language: language))
                    InfoButton(
                        title: L10n.string(.lockFooterTwo, language: language),
                        message: L10n.string(.infoLockFooter, language: language)
                    )
                }
            }
            Text(L10n.string(.footerLockedHint, language: language))
                .font(.footnote)
                .foregroundColor(.secondary)
        }
    }

    private var signatureSection: some View {
        Section(L10n.string(.signature, language: language)) {
            Button(L10n.string(.createSignature, language: language)) {
                isShowingSignature = true
            }
            .foregroundColor(Theme.brand)

            Toggle(isOn: $settings.lockSignature) {
                HStack(spacing: Theme.Spacing.xs) {
                    Text(L10n.string(.lockSignature, language: language))
                    InfoButton(
                        title: L10n.string(.lockSignature, language: language),
                        message: L10n.string(.infoLockSignature, language: language)
                    )
                }
            }
            .tint(Theme.brand)

            if settings.defaultSignaturePNG != nil {
                Button(L10n.string(.removeSignature, language: language), role: .destructive) {
                    settings.defaultSignaturePNG = nil
                }
            }
        }
    }

    private var customCurrencySection: some View {
        Section(L10n.string(.customCurrency, language: language)) {
            TextField(L10n.string(.currencyCodeExample, language: language), text: $customCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            TextField(L10n.string(.currencySymbol, language: language), text: $customSymbol)
            TextField(L10n.string(.name, language: language), text: $customName)

            Button(L10n.string(.addThisCurrency, language: language), action: addCustomCurrency)
                .foregroundColor(Theme.brand)
                .disabled(customCode.count < 3 || customSymbol.isEmpty)

            ForEach(settings.customCurrencies) { currency in
                HStack {
                    Text(currency.pickerLabel)
                    Spacer()
                    Button(role: .destructive) {
                        settings.customCurrencies.removeAll { $0.code == currency.code }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.destructive)
                }
            }
        }
    }

    private var googleSection: some View {
        Section {
            if settings.isSignedIntoGoogle {
                LabeledContent(L10n.string(.email, language: language)) {
                    Text(settings.googleAccountEmail ?? "")
                }
                Button(L10n.string(.signOut, language: language), role: .destructive) {
                    lock.removePasscode()
                    GoogleAuthService.shared.signOut(from: settings, context: context)
                }
            } else {
                Button {
                    GoogleAuthService.shared.signIn(into: settings)
                } label: {
                    // No Spacer: the label centres in the blue box rather than
                    // hugging the leading edge, which looked off on iPad where
                    // the row is much wider than the text.
                    HStack(spacing: Theme.Spacing.m) {
                        Image(systemName: "g.circle.fill")
                        Text(L10n.string(.signInWithGoogle, language: language))
                            .font(.body.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, Theme.Spacing.m)
                    .foregroundColor(.white)
                    .background(Theme.googleBlue, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        } header: {
            Text(L10n.string(.googleSignIn, language: language))
        } footer: {
            Text(L10n.string(.googleSignInHint, language: language))
        }
    }

    /// Auto-Print and Auto-Send, as on Android: each runs as soon as a receipt is generated.
    private var deliverySection: some View {
        Section {
            Toggle(isOn: $settings.autoPrint) {
                Label(L10n.string(.autoPrint, language: language), systemImage: "printer")
            }
            if settings.autoPrint {
                Button {
                    MemoPrinter.choosePrinter { settings.autoPrinterURLString = $0.absoluteString }
                } label: {
                    Label(L10n.string(.choosePrinter, language: language), systemImage: "printer.dotmatrix")
                        .foregroundColor(Theme.brand)
                }
            }
            Toggle(isOn: $settings.autoSend) {
                Label(L10n.string(.autoSend, language: language), systemImage: "paperplane")
            }
        }
    }

    /// Two-way receipt sync with the current Android app. Off by default.
    private var androidSyncSection: some View {
        Section {
            Toggle(isOn: $settings.syncWithAndroidApp) {
                Label(L10n.string(.syncWithAndroid, language: language), systemImage: "arrow.triangle.2.circlepath")
            }
            .onChange(of: settings.syncWithAndroidApp) { isOn in
                // Switching on: send this device's receipts across now rather than waiting for the next edit.
                if isOn { Task { await FirestoreSyncService.shared.pushAll(context: context) } }
            }
        } footer: {
            Text(L10n.string(.syncWithAndroidInfo, language: language))
        }
    }

    /// Auto-download PDF: a PDF of every receipt is saved as soon as it is generated, also from bulk scans.
    private var downloadSection: some View {
        Section {
            Toggle(isOn: $settings.autoDownloadPDF) {
                Label(L10n.string(.autoDownloadPDF, language: language), systemImage: "arrow.down.doc")
            }
            if settings.autoDownloadPDF {
                Button {
                    chooseForDownload = true
                    isChoosingBackupFolder = true
                } label: {
                    HStack {
                        Label(L10n.string(.chooseDownloadFolder, language: language), systemImage: "folder.badge.plus")
                            .foregroundColor(Theme.brand)
                        Spacer()
                        Text(ReceiptDownloader.locationLabel(settings: settings))
                            .font(.caption)
                            .foregroundColor(Theme.textTertiary)
                    }
                }
                if settings.downloadFolderName != nil {
                    Button(L10n.string(.useDefaultDownloadFolder, language: language)) {
                        ReceiptDownloader.useDefaultFolder(settings: settings)
                    }
                    .foregroundColor(Theme.brand)
                }
            }
        } header: {
            Text(L10n.string(.downloadLocation, language: language))
        } footer: {
            Text(L10n.string(.autoDownloadPDFInfo, language: language))
        }
    }

    private var backupSection: some View {
        Section(L10n.string(.backupAndRestore, language: language)) {
            Button {
                exportBackup()
            } label: {
                Label(L10n.string(.shareBackupFile, language: language), systemImage: "square.and.arrow.up")
                    .foregroundColor(Theme.brand)
            }
            Button {
                isImportingBackup = true
            } label: {
                Label("Restore from JSON", systemImage: "square.and.arrow.down")
                    .foregroundColor(Theme.brand)
            }
            .fileImporter(isPresented: $isImportingBackup, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    restoreBackup(from: url)
                case .failure(let error):
                    restoreMessage = error.localizedDescription
                    showRestoreResult = true
                }
            }
            .alert("Restore backup", isPresented: $showRestoreResult) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreMessage)
            }
            // Daily automatic backup, as on Android. Runs when the app is next opened after a day.
            Toggle(isOn: $settings.autoBackup) {
                Label(L10n.string(.automaticBackup, language: language), systemImage: "clock.arrow.circlepath")
            }
            if settings.autoBackup {
                Button {
                    chooseForDownload = false
                    isChoosingBackupFolder = true
                } label: {
                    HStack {
                        Label(L10n.string(.chooseBackupFolder, language: language), systemImage: "folder")
                            .foregroundColor(Theme.brand)
                        Spacer()
                        if let name = settings.autoBackupFolderName {
                            Text(name).font(.caption).foregroundColor(Theme.textTertiary)
                        }
                    }
                }
                if let last = settings.lastAutoBackup {
                    Text(String(format: L10n.string(.lastBackup, language: language),
                                last.formatted(date: .abbreviated, time: .shortened)))
                        .font(.caption)
                        .foregroundColor(Theme.textTertiary)
                }
            }
        }
        .fileImporter(isPresented: $isChoosingBackupFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            if chooseForDownload {
                ReceiptDownloader.chooseFolder(url, settings: settings)
            } else {
                AutoBackupService.chooseFolder(url, settings: settings)
                AutoBackupService.runIfDue(context: context, settings: settings, force: true)
            }
        }
    }

    private var dataSection: some View {
        Section(L10n.string(.dataManagement, language: language)) {
            Button(role: .destructive) {
                isConfirmingDeleteAll = true
            } label: {
                Label(L10n.string(.deleteAllReceipts, language: language), systemImage: "trash")
            }
        }
    }

    /// The marketing pages, grouped by what they are about rather than listed
    /// flat — six links in a row reads as a sitemap, not a menu.
    private var exploreSection: some View {
        Section(L10n.string(.explore, language: language)) {
            linkRow(.websitePage, "safari", AppLinks.home)
            linkRow(.newsUpdates, "newspaper", AppLinks.news)
            linkRow(.downloadPage, "arrow.down.circle", AppLinks.download)
            linkRow(.platformMobile, "iphone", AppLinks.mobile)
            linkRow(.platformWearables, "applewatch", AppLinks.wearables)
            linkRow(.platformSpatial, "visionpro", AppLinks.spatial)
            linkRow(.platformDriving, "car", AppLinks.driving)
            linkRow(.platformWeb, "globe", AppLinks.webApp)
            linkRow(.platformLanguages, "character.bubble", AppLinks.languages)
        }
    }

    private var supportLegalSection: some View {
        Section(L10n.string(.supportAndLegal, language: language)) {
            linkRow(.supportPage, "lifepreserver", AppLinks.support)
            linkRow(.privacyPolicy, "hand.raised", AppLinks.privacy)
            linkRow(.termsOfUse, "doc.text", AppLinks.terms)
            linkRow(.trademarksPage, "checkmark.seal", AppLinks.trademarks)
        }
    }

    /// `Link` rather than a Button opening a URL: it gets the system's own
    /// handling, including opening in Safari View on iPad and long-press preview.
    @ViewBuilder
    private func linkRow(_ key: L10n.Key, _ symbol: String, _ url: URL?) -> some View {
        if let url = url {
            Link(destination: url) {
                HStack {
                    Label(L10n.string(key, language: language), systemImage: symbol)
                        .foregroundColor(Theme.textPrimary)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.caption)
                        .foregroundColor(Theme.textTertiary)
                }
            }
        }
    }

    private var informationSection: some View {
        Section(L10n.string(.information, language: language)) {
            LabeledContent(L10n.string(.version, language: language)) {
                Text("\(AppInfo.version) (\(AppInfo.build))")
            }
            LabeledContent(L10n.string(.app, language: language)) {
                Text("Cash Memer – کیش میمر")
            }
        }
    }

    private var deviceCompatibilitySection: some View {
        Section("Connected devices & integrations") {
            Label("Camera and photo OCR", systemImage: "doc.viewfinder")
                .foregroundColor(Theme.textPrimary)
            Text("Use the Scan tab for live document capture, photo import and barcode scanning. These use native iOS scanning APIs.")
                .font(.footnote)
                .foregroundColor(Theme.textSecondary)

            Label("Bluetooth SPP accessories", systemImage: "antenna.radiowaves.left.and.right")
                .foregroundColor(Theme.textPrimary)
            Text("Android's classic Bluetooth Serial Port Profile connection cannot be reproduced on iOS. Bluetooth accessories must provide a supported BLE or Made for iPhone integration; no device-specific protocol is configured in this project.")
                .font(.footnote)
                .foregroundColor(Theme.textSecondary)

            Label("Payment terminals", systemImage: "creditcard")
                .foregroundColor(Theme.textPrimary)
            Text("No payment-terminal vendor SDK or protocol is configured. Card payments must continue through the terminal provider's own supported workflow; CashMemer does not collect or process card credentials.")
                .font(.footnote)
                .foregroundColor(Theme.textSecondary)
        }
    }

    private var contactSection: some View {
        Section {
            ContactFooter()
        }
    }

    private var signatureSheet: some View {
        NavigationStack {
            ScrollView {
                SignaturePadView(
                    signaturePNG: Binding(
                        get: { settings.defaultSignaturePNG },
                        set: { settings.defaultSignaturePNG = $0 }
                    ),
                    saveAsDefault: .constant(true)
                )
                .padding(Theme.Spacing.l)
            }
            .background(Theme.background)
            .navigationTitle(L10n.string(.createSignature, language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.string(.done, language: language)) { isShowingSignature = false }
                }
            }
        }
    }

    // MARK: - Actions

    private func updatePasscode() {
        guard newPasscode == confirmPasscode else {
            passcodeError = L10n.string(.passcodeMismatch, language: language)
            return
        }
        do {
            try lock.setPasscode(newPasscode)
            newPasscode = ""
            confirmPasscode = ""
            passcodeError = nil
        } catch {
            passcodeError = error.localizedDescription
        }
    }

    private func addCustomCurrency() {
        let code = customCode.uppercased()
        guard !settings.availableCurrencies.contains(where: { $0.code == code }) else { return }
        settings.customCurrencies.append(
            Currency(code: code, symbol: customSymbol, name: customName.isEmpty ? code : customName)
        )
        customCode = ""
        customSymbol = ""
        customName = ""
    }

    private func deleteAllReceipts() {
        // Batch delete keeps this fast on large stores, then the context is
        // reset so the UI does not hold on to deleted objects.
        let request = NSBatchDeleteRequest(fetchRequest: CDReceipt.fetchRequest())
        request.resultType = .resultTypeObjectIDs
        do {
            let result = try context.execute(request) as? NSBatchDeleteResult
            if let ids = result?.result as? [NSManagedObjectID] {
                NSManagedObjectContext.mergeChanges(
                    fromRemoteContextSave: [NSDeletedObjectsKey: ids],
                    into: [context]
                )
            }
        } catch {
            assertionFailure("Batch delete failed: \(error)")
        }
    }

    private func exportBackup() {
        guard let url = try? BackupArchive.export(context: context) else { return }
        backupURL = url
        isSharingBackup = true
    }

    private func restoreBackup(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        do {
            let count = try BackupArchive.restore(from: url, into: context)
            restoreMessage = "Restored \\(count) receipt(s). Existing records were left unchanged."
        } catch {
            restoreMessage = "Could not restore this backup: \\(error.localizedDescription)"
        }
        showRestoreResult = true
    }
}

/// Placeholders: both need a paid Apple Developer capability.
private struct AppleAccountSection: View {
    var body: some View {
        Section("Apple (not active yet)") {
            Button("Sign in with Apple and Hide My Email", systemImage: "apple.logo") {}
            Button("Apple Pay", systemImage: "creditcard") {}
        }
    }
}
