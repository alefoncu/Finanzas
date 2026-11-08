import SwiftUI
import SwiftData

/// Goal management embedded in Planning's shared goals and savings screen.
struct GoalsView: View {
    @Query(sort: \SavingsGoal.createdAt) private var goals: [SavingsGoal]
    @Query private var contributions: [GoalContribution]
    @Binding var showAdd: Bool

    private var ordered: [SavingsGoal] { SavingsGoalAnalytics.sorted(goals, contributions: contributions) }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
            // The empty state already offers "Create goal"; a second button would duplicate it.
            SectionHeader(title: loc("Goals"), actionTitle: goals.isEmpty ? nil : loc("Create goal")) {
                showAdd = true
            }
            if goals.isEmpty {
                EmptyStateView(
                    symbol: "target", title: loc("No savings goals yet."),
                    message: loc("Give your savings a purpose: a trip, an emergency fund, a new laptop."),
                    actionTitle: loc("Create goal"), action: { showAdd = true }
                )
            } else {
                summary
                VStack(spacing: 14) {
                    ForEach(ordered) { goal in
                        NavigationLink(value: goal) { GoalCard(goal: goal, contributions: contributions) }.buttonStyle(PressableStyle())
                    }
                }
            }
        }
        .sheet(isPresented: $showAdd) { GoalEditorView(goal: nil) }
    }

    private var summary: some View {
        let active = goals.filter { !$0.isArchived }
        let saved = active.reduce(0) { $0 + SavingsGoalAnalytics.saved($1, contributions: contributions) }
        let target = active.reduce(0) { $0 + $1.targetAmount }
        return FinanceCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(loc("Saved towards your goals")).eyebrowStyle()
                HStack(alignment: .firstTextBaseline) {
                    CurrencyText(amount: saved, font: AppTheme.amountFont(.largeTitle))
                    Text("/ \(CurrencyFormatter.string(target))").foregroundStyle(AppTheme.textSecondary)
                }
                ProgressBar(progress: target > 0 ? saved / target : 0)
            }
        }
    }
}

struct GoalCard: View {
    let goal: SavingsGoal
    let contributions: [GoalContribution]

    var body: some View {
        let progress = SavingsGoalAnalytics.progress(goal, contributions: contributions)
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: goal.symbolName)
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(AppTheme.accent)
                        .frame(width: 40, height: 40).background(AppTheme.accent.opacity(0.12), in: .circle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.name).font(.headline).foregroundStyle(AppTheme.textPrimary)
                        if let date = goal.targetDate { Text(loc("By %@", DateFormat.full(date))).font(.caption).foregroundStyle(AppTheme.textSecondary) }
                    }
                    Spacer()
                    statusBadge(progress)
                }
                HStack(alignment: .firstTextBaseline) {
                    CurrencyText(amount: progress.saved, font: AppTheme.amountFont(.title2))
                    Text("/ \(CurrencyFormatter.string(progress.target))").font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                    Spacer()
                    Text(CurrencyFormatter.percent(progress.fraction, digits: 0)).font(.subheadline.weight(.semibold).monospacedDigit())
                }
                ProgressBar(progress: progress.fraction, tint: progress.status == .completed ? AppTheme.positive : AppTheme.accent,
                            marker: progress.status == .completed ? nil : GoalPace.timeFraction(createdAt: goal.createdAt, targetDate: goal.targetDate))
                Text(GoalText.guidance(progress)).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
        }
        .opacity(goal.isArchived ? 0.55 : 1)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func statusBadge(_ progress: GoalProgress) -> some View {
        switch progress.status {
        case .completed: Label(loc("Completed"), systemImage: "checkmark.seal.fill").foregroundStyle(AppTheme.positive)
        case .onTrack: Label(loc("On track"), systemImage: "checkmark.circle").foregroundStyle(AppTheme.accent)
        case .behind: Label(loc("Behind"), systemImage: "exclamationmark.circle").foregroundStyle(AppTheme.warning)
        case .overdue: Label(loc("Overdue"), systemImage: "clock.badge.exclamationmark").foregroundStyle(AppTheme.negative)
        case .noDeadline: EmptyView()
        }
    }
}

/// Plain-language explanation of where a goal stands. Estimates, never promises.
enum GoalText {
    static func guidance(_ p: GoalProgress) -> String {
        switch p.status {
        case .completed:
            return loc("You reached this goal.")
        case .overdue:
            return loc("The deadline has passed; %@ is still missing.", CurrencyFormatter.string(p.remaining))
        case .onTrack, .behind:
            let needed = CurrencyFormatter.string(p.requiredMonthly ?? 0)
            if p.status == .onTrack { return loc("Saving about %@ per month is enough; you need %@.", CurrencyFormatter.string(p.averageMonthly), needed) }
            return p.averageMonthly > 0
                ? loc("You need about %@ per month; at your recent pace of %@ it would take longer.", needed, CurrencyFormatter.string(p.averageMonthly))
                : loc("You need about %@ per month. Add a contribution to get started.", needed)
        case .noDeadline:
            if let date = p.projectedCompletion { return loc("At your recent pace you would reach it around %@ (an estimate).", DateFormat.monthYear(date)) }
            return loc("%@ to go. Add a contribution to see an estimate.", CurrencyFormatter.string(p.remaining))
        }
    }
}

struct GoalDetailView: View {
    let goal: SavingsGoal
    @Query private var allContributions: [GoalContribution]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var showContribution = false
    @State private var confirmDelete = false

    private var contributions: [GoalContribution] { allContributions.filter { $0.goalID == goal.id }.sorted { $0.date > $1.date } }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                GoalCard(goal: goal, contributions: allContributions)
                HStack(spacing: 10) {
                    Button { showContribution = true } label: { Label(loc("Add money"), systemImage: "plus.circle.fill") }
                        .buttonStyle(PrimaryButtonStyle())
                    Button { goalToggleArchive() } label: { Label(goal.isArchived ? loc("Restore") : loc("Archive"), systemImage: "archivebox") }
                        .buttonStyle(SecondaryButtonStyle())
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: loc("History"))
                    FinanceCard(padding: 6) {
                        VStack(spacing: 0) {
                            if goal.startingAmount > 0 {
                                row(loc("Starting amount"), DateFormat.full(goal.createdAt), goal.startingAmount)
                            }
                            ForEach(contributions) { item in
                                row(item.note.isEmpty ? (item.amount >= 0 ? loc("Contribution") : loc("Withdrawal")) : item.note, DateFormat.full(item.date), item.amount)
                                    .contextMenu { Button(loc("Delete"), role: .destructive) { context.delete(item); context.saveOrRollback("goals") } }
                                if item.id != contributions.last?.id { Divider().overlay(AppTheme.separator) }
                            }
                            if contributions.isEmpty && goal.startingAmount <= 0 {
                                Text(loc("No contributions yet.")).font(.subheadline).foregroundStyle(AppTheme.textSecondary).padding(14)
                            }
                        }
                    }
                }

                Text(loc("Goals only track your plan. They do not move or reserve any real money."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary).multilineTextAlignment(.center)

                Button(role: .destructive) { confirmDelete = true } label: { Label(loc("Delete goal"), systemImage: "trash") }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(AppTheme.Spacing.screen)
            .contentColumn(maxWidth: 680)
        }
        .screenBackground()
        .financeTouchBar(context: "goalDetail", items: [
            .button(TouchBarButton(id: "back", title: "", symbol: "chevron.backward", label: loc("Back"), action: { dismiss() })),
            .button(TouchBarButton(id: "edit", title: loc("Edit"), symbol: "pencil", action: { showEdit = true }))
        ], primary: TouchBarButton(id: "contribution", title: loc("Add money"), symbol: "plus", prominent: true,
                                   action: { showContribution = true }),
                         isPresented: showEdit || showContribution || confirmDelete)
        .navigationTitle(goal.name)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button(loc("Edit")) { showEdit = true } } }
        .sheet(isPresented: $showEdit) { GoalEditorView(goal: goal) }
        .sheet(isPresented: $showContribution) { ContributionView(goal: goal) }
        .confirmationDialog(loc("Delete this goal?"), isPresented: $confirmDelete) {
            Button(loc("Delete"), role: .destructive) {
                contributions.forEach(context.delete)
                context.delete(goal)
                if context.saveOrRollback("goals") { dismiss() }
            }
        } message: { Text(loc("Its contribution history is deleted too.")) }
    }

    private func goalToggleArchive() {
        goal.isArchived.toggle()
        context.saveOrRollback("goals")
    }

    private func row(_ title: String, _ subtitle: String, _ amount: Double) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).foregroundStyle(AppTheme.textPrimary)
                Text(subtitle).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
            Spacer()
            CurrencyText(amount: amount, signed: true, font: .subheadline.weight(.semibold).monospacedDigit(), color: amount.signColor)
        }
        .padding(12)
        .accessibilityElement(children: .combine)
    }
}

struct GoalEditorView: View {
    let goal: SavingsGoal?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var targetText = ""
    @State private var startText = ""
    @State private var hasDeadline = true
    @State private var deadline = Calendar.current.date(byAdding: .month, value: 6, to: Date()) ?? Date()
    @State private var symbol = "target"
    @State private var error: String?

    private static func symbolLabel(_ name: String) -> String {
        switch name {
        case "target": return loc("Target")
        case "airplane": return loc("Trip")
        case "house.fill": return loc("Home")
        case "car.fill": return loc("Car")
        case "laptopcomputer": return loc("Laptop")
        case "graduationcap.fill": return loc("Studies")
        case "gift.fill": return loc("Gift")
        case "heart.fill": return loc("Health")
        case "shield.fill": return loc("Emergency fund")
        case "banknote.fill": return loc("Cash")
        case "figure.walk": return loc("Activity")
        case "camera.fill": return loc("Camera")
        default: return name
        }
    }
    private static let symbols = ["target", "airplane", "house.fill", "car.fill", "laptopcomputer", "graduationcap.fill", "gift.fill", "heart.fill", "shield.fill", "banknote.fill", "figure.walk", "camera.fill"]
    private var target: Double? { AmountParser.parse(targetText).map(abs).flatMap { $0 > 0 ? $0 : nil } }
    private var starting: Double { AmountParser.parse(startText).map(abs) ?? 0 }
    private var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && target != nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: goal == nil ? loc("New goal") : loc("Edit goal"))

            Form {
                TextField(loc("Name"), text: $name, prompt: Text(loc("Trip to Japan")))
                TextField(loc("Target amount"), text: $targetText, prompt: Text("3000"))
                TextField(loc("Already saved"), text: $startText, prompt: Text("0"))
                Toggle(loc("Deadline"), isOn: $hasDeadline)
                if hasDeadline { DatePicker(loc("Reach it by"), selection: $deadline, in: Date()..., displayedComponents: .date) }
                LabeledContent(loc("Icon")) {
                    HStack(spacing: 4) {
                        ForEach(Self.symbols, id: \.self) { name in
                            Button { symbol = name } label: {
                                Image(systemName: name).frame(width: 26, height: 26)
                                    .foregroundStyle(symbol == name ? AppTheme.onAccent : AppTheme.textPrimary)
                                    .background(symbol == name ? AppTheme.accent : .clear, in: .circle)
                            }
                            .buttonStyle(.plain).help(Self.symbolLabel(name)).accessibilityLabel(Self.symbolLabel(name)).accessibilityAddTraits(symbol == name ? .isSelected : [])
                        }
                    }
                }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden)

            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative).padding(.horizontal, 24) }
            SheetFooter(confirmTitle: loc("Save"), isDisabled: !isValid, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 520, height: 520)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: !isValid, onCancel: { dismiss() }, onConfirm: save)
        .onAppear {
            guard let goal else { return }
            name = goal.name
            targetText = CurrencyFormatter.editable(goal.targetAmount, maxFractionDigits: 2)
            startText = goal.startingAmount > 0 ? CurrencyFormatter.editable(goal.startingAmount, maxFractionDigits: 2) : ""
            hasDeadline = goal.targetDate != nil
            deadline = goal.targetDate ?? deadline
            symbol = goal.symbolName
        }
    }

    private func save() {
        guard let target else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let goal {
            goal.name = trimmed; goal.targetAmount = target; goal.startingAmount = starting
            goal.targetDate = hasDeadline ? deadline : nil; goal.symbolName = symbol
        } else {
            context.insert(SavingsGoal(name: trimmed, targetAmount: target, targetDate: hasDeadline ? deadline : nil, symbolName: symbol, startingAmount: starting))
        }
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}

struct ContributionView: View {
    let goal: SavingsGoal
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var isWithdrawal = false
    @State private var error: String?

    private var amount: Double? { AmountParser.parse(amountText).map(abs).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: goal.name)
            Form {
                Picker("", selection: $isWithdrawal) {
                    Text(loc("Add money")).tag(false)
                    Text(loc("Take money out")).tag(true)
                }
                .pickerStyle(.segmented).labelsHidden()
                TextField(loc("Amount"), text: $amountText, prompt: Text("100"))
                DatePicker(loc("Date"), selection: $date, displayedComponents: .date)
                TextField(loc("Note (optional)"), text: $note)
            }
            .formStyle(.grouped).scrollContentBackground(.hidden)
            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative).padding(.horizontal, 24) }
            SheetFooter(confirmTitle: loc("Save"), isDisabled: amount == nil, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 440, height: 400)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: amount == nil, onCancel: { dismiss() }, onConfirm: save)
    }

    private func save() {
        guard let amount else { return }
        context.insert(GoalContribution(goalID: goal.id, amount: isWithdrawal ? -amount : amount, date: date, note: note.trimmingCharacters(in: .whitespacesAndNewlines)))
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
