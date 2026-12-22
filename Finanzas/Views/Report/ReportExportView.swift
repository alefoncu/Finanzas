import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct PDFFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    static var writableContentTypes: [UTType] { [.pdf] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Pick a month or a year and save a printable PDF summary (built on this Mac, nothing is uploaded).
struct ReportExportView: View {
    @Query private var transactions: [FinanceTransaction]
    @Query private var budgets: [Budget]
    @Query private var loans: [Loan]
    @Query private var positions: [InvestmentPosition]
    @Query private var investmentTransactions: [InvestmentTransaction]
    @Query private var goals: [SavingsGoal]
    @Query private var contributions: [GoalContribution]
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppPreferences.openingBalanceKey) private var openingBalance = 0.0

    private enum Kind: String, CaseIterable, Identifiable { case month, year; var id: String { rawValue } }
    @State private var kind: Kind = .month
    @State private var month = Calendar.current.startOfMonth(for: Date())
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var document: PDFFileDocument?
    @State private var showExporter = false
    @State private var message: String?

    private var period: ReportPeriod { kind == .month ? .month(month) : .year(year) }

    private var data: ReportData {
        ReportBuilder.make(period: period, transactions: transactions, budgets: budgets, loans: loans, positions: positions, investmentTransactions: investmentTransactions,
                           goals: goals, contributions: contributions, openingBalance: openingBalance)
    }

    var body: some View {
        let report = data
        VStack(spacing: 0) {
            SheetTitle(title: loc("PDF report"))

            ScrollView {
                VStack(spacing: 18) {
                    Picker("", selection: $kind) {
                        Text(loc("Month")).tag(Kind.month)
                        Text(loc("Year")).tag(Kind.year)
                    }
                    .pickerStyle(.segmented).labelsHidden()

                    PeriodStepper(title: period.title, minTitleWidth: 180, previous: { shift(-1) }, next: { shift(1) })

                    FinanceCard {
                        VStack(alignment: .leading, spacing: 10) {
                            row(loc("Income"), CurrencyFormatter.string(report.income), AppTheme.positive)
                            row(loc("Expenses"), CurrencyFormatter.string(report.expenses), AppTheme.textPrimary)
                            row(loc("Net"), CurrencyFormatter.string(report.net, signed: true), report.net.signColor)
                            Divider().overlay(AppTheme.separator)
                            Text(loc("%d movements in this period", report.movementCount)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                    }

                    Text(loc("The report is generated on this Mac and contains your data: share it only with people you trust."))
                        .font(.caption).foregroundStyle(AppTheme.textSecondary).multilineTextAlignment(.center)
                    if let message { Text(message).font(.footnote).foregroundStyle(AppTheme.textSecondary) }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 12)
            SheetFooter(cancelTitle: loc("Close"), confirmTitle: loc("Export PDF…"), isDisabled: report.movementCount == 0,
                        onCancel: { dismiss() }, onConfirm: { export(report) })
        }
        .sheetFrame(width: 460, height: 500)
        .sheetActionsTouchBar(cancelTitle: loc("Close"), confirmTitle: loc("Export PDF…"),
                              isDisabled: report.movementCount == 0,
                              items: [
                                .segments(TouchBarSegments(id: "reportKind", label: loc("PDF report"),
                                    options: [loc("Month"), loc("Year")].map { TouchBarSegment(title: $0) },
                                    selected: kind == .month ? 0 : 1, select: { kind = $0 == 0 ? .month : .year })),
                                touchBarPeriod(title: period.title, label: kind == .month ? loc("Month") : loc("Year"),
                                    previousTitle: kind == .month ? loc("Previous month") : loc("Previous year"),
                                    nextTitle: kind == .month ? loc("Next month") : loc("Next year"), previous: { shift(-1) },
                                    current: { month = Calendar.current.startOfMonth(for: Date()); year = Calendar.current.component(.year, from: Date()) },
                                    next: { shift(1) })
                              ], onCancel: { dismiss() }, onConfirm: { export(report) })
        .background(AppTheme.background)
        .fileExporter(isPresented: $showExporter, document: document, contentType: .pdf, defaultFilename: "Finanzas-\(period.fileStem)") { result in
            switch result {
            case .success: message = loc("Exported."); dismiss()
            case .failure(let error):
                ErrorLog.shared.record(.error, "report", "Could not save the PDF report.", error: error)
                message = error.localizedDescription
            }
        }
    }

    private func row(_ title: String, _ value: String, _ color: Color) -> some View {
        HStack { Text(title).foregroundStyle(AppTheme.textSecondary); Spacer(); Text(value).foregroundStyle(color).monospacedDigit() }
            .font(.subheadline)
    }

    private func shift(_ delta: Int) {
        if kind == .month { month = Calendar.current.addingMonths(delta, to: month) } else { year += delta }
    }

    private func export(_ report: ReportData) {
        let pdf = PDFReportBuilder.build(report)
        guard !pdf.isEmpty else { message = loc("The report could not be created."); return }
        document = PDFFileDocument(data: pdf)
        showExporter = true
    }
}
