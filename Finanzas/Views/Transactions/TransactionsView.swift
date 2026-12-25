import SwiftUI
import SwiftData

struct TransactionsView: View {
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router

    @State private var filter = TransactionFilter(month: Date())
    @State private var pendingDelete: FinanceTransaction?
    @State private var selection: FinanceTransaction.ID?
    @State private var groups: [DayGroup] = []
    @FocusState private var searchFocusedState: Bool

    @State private var allTags: [String] = []
    // Bulk editing
    @State private var selecting = false
    @State private var picked = Set<FinanceTransaction.ID>()
    @State private var confirmBulkDelete = false
    @State private var showNewTag = false
    @State private var newTagText = ""
    @State private var bulkMessage: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if transactions.isEmpty {
                    ScrollView {
                        EmptyStateView(
                            symbol: "tray", title: loc("Your financial story starts here."),
                            message: loc("Add a movement by hand or import your bank statement."),
                            actionTitle: loc("Add transaction"), action: { router.showAddTransaction = true },
                            secondaryTitle: loc("Import bank statement"), secondaryAction: { router.showImport = true }
                        )
                    }
                } else if groups.isEmpty {
                    ScrollView {
                        EmptyStateView(symbol: "magnifyingglass", title: loc("No transactions match"),
                                       message: filter.isSearching ? loc("Nothing matches in any month. Try other words or an amount.") : loc("Try another month or clear the filters."))
                        if hasFilters {
                            Button(loc("Clear filters")) { clearFilters() }.buttonStyle(SecondaryButtonStyle())
                        }
                    }
                } else {
                    list
                }
            }
            .screenBackground()
            .financeTouchBar(context: "transactions", items: touchBarItems, principal: "period",
                             isPresented: confirmBulkDelete || showNewTag || pendingDelete != nil)
            .navigationTitle(loc("Transactions"))
            .navigationDestination(for: FinanceTransaction.self) { TransactionDetailView(transaction: $0) }
            .searchable(text: $filter.search, prompt: loc("Search transactions"))
            .searchFocused($searchFocusedState)
            .onChange(of: router.searchRequest, initial: true) { _, request in
                guard request > 0 else { return }
                searchFocusedState = true
                router.searchRequest = 0
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if !transactions.isEmpty {
                        Button { toggleSelecting() } label: {
                            Label(selecting ? loc("Done") : loc("Select"), systemImage: selecting ? "checkmark.circle.fill" : "checkmark.circle")
                        }
                        .help(selecting ? loc("Finish selecting") : loc("Select several movements to edit them together"))
                    }
                    Button { router.showImport = true } label: { Label(loc("Import statement"), systemImage: "square.and.arrow.down") }
                        .help(loc("Import bank statement"))
                    Button { router.showAddTransaction = true } label: { Label(loc("Add"), systemImage: "plus") }
                        .help(loc("Add transaction"))
                }
            }
            .onChange(of: router.inspectRequest, initial: true) { _, request in
                guard let request else { return }
                selection = request
                router.inspectRequest = nil
            }
            .onChange(of: filter) { selection = nil }
            .refreshOnFinanceSave(id: filter) {
                groups = TransactionFilter.groupedByDay(filter.apply(to: transactions))
                allTags = TagAnalytics.allTags(transactions)
                let ids = Set(groups.flatMap(\.transactions).map(\.id))
                if !picked.isSubset(of: ids) { picked.formIntersection(ids) }
            }
            .confirmationDialog(loc("Delete this transaction?"), isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
                Button(loc("Delete"), role: .destructive) {
                    if let tx = pendingDelete { context.delete(tx); context.saveOrRollback("transactions") }
                    pendingDelete = nil
                }
            }
            .confirmationDialog(loc("Delete the selected movements?"), isPresented: $confirmBulkDelete, titleVisibility: .visible) {
                Button(loc("Delete %d movements", pickedTransactions.count), role: .destructive) { deletePicked() }
            } message: { Text(loc("This cannot be undone.")) }
            .alert(loc("New tag"), isPresented: $showNewTag) {
                TextField(loc("e.g. vacation"), text: $newTagText)
                Button(loc("Add")) { applyTag(newTagText); newTagText = "" }
                Button(loc("Cancel"), role: .cancel) { newTagText = "" }
            } message: { Text(loc("It is added to every selected movement.")) }
        }
    }

    private var touchBarItems: [TouchBarItem] {
        let kinds: [TransactionKind] = [.all, .income, .expense, .transfer]
        return [
            touchBarPeriod(title: DateFormat.monthYear(filter.month), enabled: !filter.isSearching,
                           previous: { shiftMonth(-1) }, current: { filter.month = Date() }, next: { shiftMonth(1) }),
            .popover(id: "filter", title: "", symbol: "line.3.horizontal.decrease", label: loc("Type"), items: [
                .segments(TouchBarSegments(id: "kind", label: loc("Type"), options:
                    [loc("All"), loc("Income"), loc("Expenses"), loc("Transfers")].map { TouchBarSegment(title: $0) },
                    selected: kinds.firstIndex(of: filter.kind) ?? 0, select: { filter.kind = kinds[$0] })),
                .button(TouchBarButton(id: "clearFilters", title: loc("Clear filters"), enabled: hasFilters, action: clearFilters))
            ]),
            .button(TouchBarButton(id: "selection", title: selecting ? loc("Done") : "", symbol: "checkmark.circle",
                                  label: selecting ? loc("Finish selecting") : loc("Select"),
                                  enabled: !transactions.isEmpty, action: toggleSelecting))
        ]
    }

    private var hasFilters: Bool {
        filter.kind != .all || filter.category != nil || filter.tag != nil || filter.source != nil || !filter.search.isEmpty
    }

    private func clearFilters() {
        filter = TransactionFilter(month: filter.month)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 32) {
                    monthNavigation
                    Spacer(minLength: 24)
                    monthTotals
                }
                VStack(alignment: .leading, spacing: 20) {
                    monthNavigation
                    monthTotals
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) {
                    kindPicker
                    Spacer(minLength: 0)
                    detailFilters
                }
                VStack(alignment: .leading, spacing: 12) {
                    kindPicker
                    detailFilters
                }
            }
        }
        .padding(16)
        .frame(maxWidth: AppTheme.contentWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(AppTheme.card)
        .overlay(alignment: .bottom) { AppTheme.separator.frame(height: 1) }
    }

    @ViewBuilder private var monthNavigation: some View {
        if filter.isSearching { searchHeading } else { monthPicker }
    }

    /// While searching, the month is irrelevant: results come from the whole history.
    private var searchHeading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc("Search results")).eyebrowStyle()
            Text(loc("In all months")).font(.title2.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
        }
    }

    private var monthPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(DateFormat.monthYear(filter.month).uppercasingFirstLetter)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AppTheme.textPrimary)
                    .fixedSize()
                PeriodStepper(large: true, previous: { shiftMonth(-1) }, next: { shiftMonth(1) })
            }
        }
    }

    private var kindPicker: some View {
        Picker(loc("Type"), selection: $filter.kind) {
            Text(loc("All")).tag(TransactionKind.all)
            Text(loc("Income")).tag(TransactionKind.income)
            Text(loc("Expenses")).tag(TransactionKind.expense)
            Text(loc("Transfers")).tag(TransactionKind.transfer)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: 340)
    }

    private var detailFilters: some View {
        HStack {
                Menu {
                    Picker(loc("Category"), selection: $filter.category) {
                        Text(loc("All categories")).tag(FinanceCategory?.none)
                        ForEach(FinanceCategory.allCases) { Text($0.displayName).tag(FinanceCategory?.some($0)) }
                    }
                    if !allTags.isEmpty {
                        Picker(loc("Tag"), selection: $filter.tag) {
                            Text(loc("All tags")).tag(String?.none)
                            ForEach(allTags, id: \.self) { Text("#\($0)").tag(String?.some($0)) }
                        }
                    }
                    Picker(loc("Source"), selection: $filter.source) {
                        Text(loc("All sources")).tag(TransactionSource?.none)
                        ForEach(TransactionSource.allCases) { Text($0.displayName).tag(TransactionSource?.some($0)) }
                    }
                    if hasFilters { Button(loc("Clear filters")) { clearFilters() } }
                } label: {
                    Label(loc("Filters"), systemImage: hasFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer(minLength: 0)
        }
    }

    private var monthTotals: some View {
        let shown = groups.flatMap(\.transactions)
        let income = shown.reduce(0) { $0 + $1.incomeAmount }
        let expenses = shown.reduce(0) { $0 + $1.expenseAmount }
        return HStack(spacing: 24) {
            switch filter.kind {
            case .all:
                total(loc("Income"), amount: income, color: income > 0 ? AppTheme.positive : AppTheme.textPrimary)
                total(loc("Expenses"), amount: expenses, color: AppTheme.textPrimary)
                Rectangle().fill(AppTheme.separator).frame(width: 1, height: 40)
                total(loc("Net"), amount: income - expenses, color: AppTheme.textPrimary)
            case .income:
                total(loc("Income"), amount: income, color: income > 0 ? AppTheme.positive : AppTheme.textPrimary)
            case .expense:
                total(loc("Expenses"), amount: expenses, color: AppTheme.textPrimary)
            case .transfer:
                total(loc("Transfer inflows"), amount: shown.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }, color: AppTheme.accent)
                total(loc("Transfer outflows"), amount: shown.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }, color: AppTheme.textPrimary)
            }
        }
        .help(loc("Transfers are excluded from income and expenses."))
    }

    private func total(_ title: String, amount: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(AppTheme.textSecondary)
            CurrencyText(amount: amount, font: .title3.weight(.semibold).monospacedDigit(), color: color)
        }
    }

    /// Below this width a row opens its detail on top of the list instead of beside it.
    private static let paneThreshold: CGFloat = 760
    private static let paneWidth: CGFloat = 320

    private var inspected: FinanceTransaction? {
        guard !selecting, let selection else { return nil }
        return transactions.first { $0.id == selection }
    }

    private var list: some View {
        GeometryReader { geometry in
            let beside = geometry.size.width >= Self.paneThreshold
            let shown = beside ? inspected : nil
            HStack(spacing: 0) {
                listColumn(wide: geometry.size.width - (shown == nil ? 0 : Self.paneWidth) >= 900, beside: beside)
                if let shown {
                    AppTheme.separator.frame(width: 1)
                    TransactionDetailView(transaction: shown, onClose: { selection = nil })
                        .id(shown.id)
                        .frame(width: Self.paneWidth)
                        .background(AppTheme.background)
                }
            }
        }
    }

    private func listColumn(wide: Bool, beside: Bool) -> some View {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(groups) { group in
                            Text(DateFormat.weekdayDayMonth(group.day).uppercasingFirstLetter)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(AppTheme.textSecondary)
                                .padding(.top, 10)
                                .listRowSeparator(.hidden)
                                .selectionDisabled()
                                .accessibilityAddTraits(.isHeader)
                            ForEach(group.transactions) { tx in
                                row(tx, wide: wide, beside: beside)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { pendingDelete = tx } label: { Label(loc("Delete"), systemImage: "trash") }
                                }
                                .contextMenu {
                                    Button(role: .destructive) { pendingDelete = tx } label: { Label(loc("Delete"), systemImage: "trash") }
                                }
                            }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .onDeleteCommand {
                    if selecting { if !picked.isEmpty { confirmBulkDelete = true } }
                    else if let id = selection, let tx = transactions.first(where: { $0.id == id }) { pendingDelete = tx }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if selecting {
                    bulkBar.transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(reduceMotion ? nil : AppTheme.Motion.layout, value: selecting)
            .frame(maxWidth: AppTheme.contentWidth)
            .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func row(_ tx: FinanceTransaction, wide: Bool, beside: Bool) -> some View {
        if selecting {
            Button { togglePicked(tx) } label: {
                HStack(spacing: 12) {
                    Image(systemName: picked.contains(tx.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(picked.contains(tx.id) ? AppTheme.accent : AppTheme.textSecondary)
                        .accessibilityHidden(true)
                    TransactionRow(transaction: tx, showAccount: true, ledgerLayout: true, wideLayout: wide).padding(.vertical, 3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(picked.contains(tx.id) ? .isSelected : [])
        } else if beside {
            TransactionRow(transaction: tx, showAccount: true, ledgerLayout: true, wideLayout: wide)
                .padding(.vertical, 3)
                .contentShape(Rectangle())
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { selection = tx.id }
        } else {
            NavigationLink(value: tx) {
                TransactionRow(transaction: tx, showAccount: true, ledgerLayout: true, wideLayout: wide).padding(.vertical, 3)
            }
        }
    }

    // MARK: Bulk editing

    private var visible: [FinanceTransaction] { groups.flatMap(\.transactions) }
    private var pickedTransactions: [FinanceTransaction] { visible.filter { picked.contains($0.id) } }

    private func toggleSelecting() {
        selecting.toggle()
        if !selecting { picked = []; bulkMessage = nil }
    }

    private func togglePicked(_ tx: FinanceTransaction) {
        if picked.contains(tx.id) { picked.remove(tx.id) } else { picked.insert(tx.id) }
        bulkMessage = nil
    }

    /// One row when it fits; in a narrow window the actions move to a second row instead of squeezing the words.
    private var bulkBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                bulkSelection
                Spacer()
                bulkActions
            }
            VStack(spacing: 8) {
                HStack(spacing: 14) {
                    bulkSelection
                    Spacer(minLength: 0)
                }
                HStack(spacing: 14) {
                    Spacer(minLength: 0)
                    bulkActions
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 10)
        // Controls float above the list on one Liquid Glass layer; the buttons inside stay plain (no glass on glass).
        .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 24).padding(.bottom, 14).padding(.top, 6)
        .controlSize(.regular)
    }

    @ViewBuilder private var bulkSelection: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(loc("%d selected", picked.count)).font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize()
                if let bulkMessage { Text(bulkMessage).font(.caption).foregroundStyle(AppTheme.textSecondary) }
            }
            Button(picked.count == visible.count ? loc("Clear selection") : loc("Select all")) {
                picked = picked.count == visible.count ? [] : Set(visible.map(\.id))
                bulkMessage = nil
            }
            .buttonStyle(.borderless).fixedSize()
    }

    private var bulkActions: some View {
        HStack(spacing: 14) {
            Menu {
                Section(loc("Expenses")) {
                    ForEach(FinanceCategory.expenseCategories) { category in
                        Button { applyCategory(category) } label: { Label(category.displayName, systemImage: category.symbolName) }
                    }
                }
                Section(loc("Income")) {
                    ForEach(FinanceCategory.incomeCategories) { category in
                        Button { applyCategory(category) } label: { Label(category.displayName, systemImage: category.symbolName) }
                    }
                }
            } label: { Label(loc("Category"), systemImage: "square.grid.2x2") }
            .menuStyle(.button).fixedSize()
            Menu {
                Button(loc("New tag…")) { showNewTag = true }
                if !allTags.isEmpty {
                    Menu(loc("Add tag")) { ForEach(allTags, id: \.self) { tag in Button("#\(tag)") { applyTag(tag) } } }
                }
                let present = TransactionBulkEdit.tags(in: pickedTransactions)
                if !present.isEmpty {
                    Menu(loc("Remove tag")) { ForEach(present, id: \.self) { tag in Button("#\(tag)") { removeTag(tag) } } }
                }
            } label: { Label(loc("Tag"), systemImage: "tag") }
            .menuStyle(.button).fixedSize()
            Button(role: .destructive) { confirmBulkDelete = true } label: { Label(loc("Delete"), systemImage: "trash") }
                .tint(AppTheme.negative)
        }
        .fixedSize()
        .disabled(picked.isEmpty)
    }

    private func finishBulk(_ result: BulkEditResult, whatChanged: String) {
        guard context.saveOrRollback("transactions") else { return }
        var parts = [loc(whatChanged, result.changed)]
        if result.skipped > 0 { parts.append(loc("%d unchanged", result.skipped)) }
        bulkMessage = parts.joined(separator: " · ")
    }

    private func applyCategory(_ category: FinanceCategory) {
        guard !picked.isEmpty else { return }
        finishBulk(TransactionBulkEdit.setCategory(category, on: pickedTransactions), whatChanged: "%d movements updated")
    }

    private func applyTag(_ tag: String) {
        guard !picked.isEmpty else { return }
        finishBulk(TransactionBulkEdit.addTag(tag, to: pickedTransactions), whatChanged: "%d movements updated")
    }

    private func removeTag(_ tag: String) {
        guard !picked.isEmpty else { return }
        finishBulk(TransactionBulkEdit.removeTag(tag, from: pickedTransactions), whatChanged: "%d movements updated")
    }

    private func deletePicked() {
        let doomed = pickedTransactions
        doomed.forEach(context.delete)
        if context.saveOrRollback("transactions") {
            picked = []
            bulkMessage = loc("%d movements deleted", doomed.count)
        }
    }

    private func shiftMonth(_ delta: Int) {
        filter.month = Calendar.current.addingMonths(delta, to: filter.month)
    }
}

#if DEBUG
#Preview {
    TransactionsView()
        .modelContainer(PreviewData.container())
        .environment(AppRouter())
        .frame(width: 900, height: 700)
}
#endif
