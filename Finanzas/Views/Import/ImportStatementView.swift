import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Root of the import wizard: file → sheet → mapping → preview → review → result.
struct ImportStatementView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var model = ImportViewModel()
    @State private var showImporter = false
    @State private var isTargeted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let types: [UTType] = [.commaSeparatedText, .plainText, UTType(filenameExtension: "xlsx") ?? .data, UTType(filenameExtension: "tsv") ?? .plainText]

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider().overlay(AppTheme.separator)
            ZStack {
                content
                    .id(model.step)
                    .transition(reduceMotion ? .identity : AppTheme.Motion.reveal)
            }
            .animation(reduceMotion ? nil : AppTheme.Motion.layout, value: model.step)
        }
        .sheetFrame(width: 860, height: 700)
        .background(AppTheme.background)
        .workflowTouchBar(id: "import", items: importTouchBarItems, principal: "importAction")
        #if DEBUG
        // Lets a debug run open the wizard on a file without the system picker: `-importDemoFile <path>`.
        .task {
            if let path = UserDefaults.standard.string(forKey: "importDemoFile"), model.step == .pickFile {
                await model.load(url: URL(fileURLWithPath: path), context: context)
            }
        }
        #endif
        .fileImporter(isPresented: $showImporter, allowedContentTypes: Self.types) { result in
            switch result {
            case .success(let url): Task { await model.load(url: url, context: context) }
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
    }

    private var importTouchBarItems: [TouchBarItem] {
        var items: [TouchBarItem] = [
            .button(TouchBarButton(id: "cancelImport", title: model.step == .result ? loc("Done") : loc("Cancel"),
                                  action: { dismiss() }))
        ]
        switch model.step {
        case .pickFile:
            items.append(.button(TouchBarButton(id: "importAction", title: loc("Choose file…"), symbol: "folder",
                                               prominent: true, action: { showImporter = true })))
        case .mapping:
            items.append(.button(TouchBarButton(id: "importAction", title: loc("Continue"), symbol: "arrow.right",
                enabled: model.mapping.isUsable && model.mapping.descriptionColumn != nil, prominent: true,
                action: { model.confirmMapping() })))
        case .preview:
            items.append(.button(TouchBarButton(id: "review", title: loc("Review"), symbol: "checklist",
                enabled: !model.reviewQueue.isEmpty, action: { model.step = .review })))
            items.append(.button(TouchBarButton(id: "importAction", title: loc("Import %d movements", model.summary.selected),
                symbol: "square.and.arrow.down", enabled: model.summary.selected > 0 && model.pendingRateCount == 0,
                prominent: true, action: { model.commit(context: context) })))
        case .review:
            items.append(.button(TouchBarButton(id: "importAction", title: loc("Back to preview"), symbol: "arrow.left",
                                               action: { model.step = .preview })))
        case .investmentPreview:
            let selected = model.investmentPreview?.activities.contains { $0.shouldImport && !$0.isDuplicate } == true
            items.append(.button(TouchBarButton(id: "importAction", title: loc("Import"), symbol: "square.and.arrow.down",
                enabled: selected, prominent: true, action: { model.commit(context: context) })))
        case .chooseSheet, .loading, .result: break
        }
        return items
    }

    private var toolbar: some View {
        HStack {
            Text(title).eyebrowStyle()
            Spacer()
            if model.step == .preview || model.step == .review {
                Button(loc("Start over")) { model.reset() }
            }
            Button(model.step == .result ? loc("Done") : loc("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(SecondaryButtonStyle())
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
    }

    private var title: String {
        switch model.step {
        case .pickFile, .loading: return loc("Import statement")
        case .chooseSheet: return loc("Choose worksheet")
        case .mapping: return loc("Confirm columns")
        case .investmentPreview: return loc("Review investment activity")
        case .preview: return loc("Review before importing")
        case .review: return loc("Quick review")
        case .result: return loc("Import complete")
        }
    }

    @ViewBuilder private var content: some View {
        switch model.step {
        case .pickFile: dropZone
        case .loading: ProgressView(loc("Analyzing file…")).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .chooseSheet: sheetChooser
        case .mapping: ColumnMappingView(model: model)
        case .investmentPreview: InvestmentImportPreviewView(model: model)
        case .preview: ImportPreviewView(model: model)
        case .review: CategoryReviewView(model: model)
        case .result: ImportResultView(model: model) { dismiss() }
        }
    }

    private var dropZone: some View {
        VStack(spacing: 20) {
            Spacer()
            Button { showImporter = true } label: {
                VStack(spacing: 14) {
                    Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 44, weight: .light)).foregroundStyle(AppTheme.accent)
                    Text(loc("Import bank or investment statement")).font(.title2.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
                    Text("CSV · XLSX").font(.headline).foregroundStyle(AppTheme.textSecondary)
                    Text(loc("Click to choose a file, or drop it here")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                }
                .frame(maxWidth: 520, minHeight: 240)
                .background(isTargeted ? AppTheme.accent.opacity(0.10) : AppTheme.card,
                            in: .rect(cornerRadius: AppTheme.Radius.card, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous)
                        .strokeBorder(isTargeted ? AppTheme.accent : AppTheme.separator.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [8, 6]))
                )
                .animation(reduceMotion ? nil : AppTheme.Motion.highlight, value: isTargeted)
            }
            .buttonStyle(PressableStyle())
            .dropDestination(for: URL.self) { urls, _ in
                guard let url = urls.first else { return false }
                Task { await model.load(url: url, context: context) }
                return true
            } isTargeted: { isTargeted = $0 }

            Label(loc("Your statement is processed locally on this Mac."), systemImage: "lock.shield")
                .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            Text(loc("Nothing is uploaded and the original file is not stored."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
            if let message = model.errorMessage {
                Text(message).font(.subheadline).foregroundStyle(AppTheme.negative).multilineTextAlignment(.center).frame(maxWidth: 520)
            }
            Spacer()
        }
        .padding(24)
    }

    private var sheetChooser: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(loc("This workbook has several sheets that look like movements. Which one has your bank movements?"))
                    .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                ForEach(model.candidates) { candidate in
                    Button { model.select(candidate) } label: {
                        FinanceCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(candidate.table.sheetName).font(.headline).foregroundStyle(AppTheme.textPrimary)
                                    Text(loc("%d movements detected", candidate.validRows)).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(24)
        }
    }
}
