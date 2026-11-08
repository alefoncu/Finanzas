import SwiftUI
import SwiftData

struct IncomeGrowthView: View {
    let records: [PlanningRecord]
    @Environment(\.modelContext) private var context
    @State private var showSalary = false
    @State private var editingProject: SideProject?
    @State private var error: String?
    private var salary: SalaryPreparation { (try? PlanningStore.value(records, as: SalaryPreparation.self)) ?? SalaryPreparation() }
    private var projects: [SideProject] { ((try? PlanningStore.values(records, as: SideProject.self)) ?? []).sorted { $0.startedAt < $1.startedAt } }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SectionHeader(title: loc("Salary negotiation"), actionTitle: loc("Prepare and edit scripts")) {
                showSalary = true
            }
            PlanningNote(text: loc("Local, editable templates using the details you provide. Annual gross salary is entered manually; it is never inferred from net bank receipts. Market evidence must include a source, date and comparable role."))
            ForEach(IncomeGrowthTemplates.salary(salary)) { script in
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(script.title).font(.headline)
                        Text(script.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            DisclosureGroup(loc("Objections and a one-hour rehearsal")) {
                VStack(alignment: .leading, spacing: 10) {
                    PlanningNote(text: loc("Too early: ask which results and review date would support a raise. Salary band: ask about the next level and its criteria. No budget: discuss alternatives and confirm a review date."))
                    ForEach(IncomeGrowthTemplates.rehearsal, id: \.self) { Text($0).font(.callout) }
                }.padding(.top, 12)
            }
            Divider()
            SectionHeader(title: loc("Side projects"), actionTitle: loc("Add project")) {
                editingProject = SideProject()
            }
            PlanningNote(text: loc("Test ideas within a budget and time limit. Ratings and market evidence are yours; the app does not claim to validate demand or guarantee a first customer. Project figures do not create bank movements."))
            if let error { Text(error).foregroundStyle(AppTheme.negative) }
            if projects.isEmpty { PlanningNote(text: loc("Add an idea to create a 30-day experiment and compare it with other projects.")) }
            if !projects.isEmpty { comparison }
            ForEach(projects) { project in projectCard(project) }
        }
        .sheet(isPresented: $showSalary) { SalaryPreparationEditor(preparation: salary) }
        .sheet(item: $editingProject) { SideProjectEditor(project: $0) }
    }

    private var comparison: some View {
        DisclosureGroup(loc("Compare project assumptions")) {
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 12) {
                    GridRow {
                        Text(loc("Project")); Text(loc("Ease")); Text(loc("Speed")); Text(loc("Demand"))
                        Text(loc("Competition")); Text(loc("Scalability")); Text(loc("Risk")); Text(loc("Unit margin"))
                    }.font(.caption.bold())
                    ForEach(projects) { project in
                        GridRow {
                            Text(project.name)
                            ForEach(Array([project.ease, project.speed, project.demand, project.competition, project.scalability, project.risk].enumerated()), id: \.offset) { _, value in
                                Text(value == 0 ? loc("Unassessed") : "\(value)/5")
                            }
                            CurrencyText(amount: IncomeGrowthTemplates.projectMargin(project), font: .callout)
                        }
                    }
                }.padding(.vertical, 12)
            }
            PlanningNote(text: loc("Ratings 1–5 are manual. Higher competition and risk mean more exposure, not a better score. No automatic ranking is generated."))
        }
    }

    private func projectCard(_ project: SideProject) -> some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack { Text(project.name).font(.headline); Spacer(); Button(loc("Edit")) { editingProject = project } }
                if !project.hypothesis.isEmpty { Text(project.hypothesis) }
                LabeledContent(loc("Budget limit"), value: CurrencyFormatter.string(project.budget))
                LabeledContent(loc("Hours available per week"), value: String(format: "%.1f", locale: AppPreferences.locale, project.weeklyHours))
                LabeledContent(loc("Observed revenue minus costs"), value: CurrencyFormatter.string(project.actualRevenue - project.actualCosts))
                if project.actualHours > 0 {
                    LabeledContent(loc("Observed net per hour"), value: CurrencyFormatter.string((project.actualRevenue - project.actualCosts) / project.actualHours))
                }
                Text(loc("Units to recover the initial budget: %@", IncomeGrowthTemplates.breakEvenUnits(project).map(String.init) ?? loc("No positive unit margin"))).font(.caption)
                Text(loc("Review on %@", DateFormat.full(Calendar.current.date(byAdding: .day, value: 30, to: project.startedAt)!))).font(.caption)
                if project.actualCosts > project.budget { Text(loc("Recorded costs exceed this project's budget.")).foregroundStyle(AppTheme.negative) }
                DisclosureGroup(loc("30-day launch checklist and results")) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(IncomeGrowthTemplates.projectSteps.enumerated()), id: \.offset) { index, text in
                            Toggle(text, isOn: Binding(get: { project.completedSteps.contains(index) }, set: { value in
                                var edit = project; edit.completedSteps.removeAll { $0 == index }
                                if value { edit.completedSteps.append(index) }
                                save(edit)
                            }))
                        }
                        if !project.evidence.isEmpty { Text(project.evidence).textSelection(.enabled) }
                        if !project.successCriteria.isEmpty { LabeledContent(loc("Success criteria"), value: project.successCriteria) }
                        if !project.results.isEmpty { Text(project.results).textSelection(.enabled) }
                    }.padding(.top, 12)
                }
            }
        }
    }
    private func save(_ project: SideProject) {
        do { try PlanningStore.save(project, key: project.id.uuidString, in: context) }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}

private struct SalaryPreparationEditor: View {
    @State var preparation: SalaryPreparation
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    private var originalScripts: [SalaryScript] {
        var copy = preparation; copy.scriptOverrides = []
        return IncomeGrowthTemplates.salary(copy)
    }
    var body: some View {
        PlanningSheet(title: loc("Prepare salary negotiation"), error: error, save: save) {
            TextField(loc("Role"), text: $preparation.role)
            TextField(loc("Company or sector"), text: $preparation.sector)
            TextField(loc("Experience"), text: $preparation.experience)
            TextField(loc("Measurable achievements"), text: $preparation.achievements, axis: .vertical)
            PlanningNumberField(title: loc("Current annual gross salary"), value: $preparation.currentAnnualGross)
            PlanningNumberField(title: loc("Target annual gross salary"), value: $preparation.targetAnnualGross)
            TextField(loc("Market evidence: source, date, location and comparable role"), text: $preparation.marketEvidence, axis: .vertical)
            TextField(loc("Acceptable alternatives"), text: $preparation.alternatives, axis: .vertical)
            Section(loc("Edit the three scripts")) {
                ForEach(originalScripts) { script in
                    Text(script.title).font(.headline)
                    TextEditor(text: Binding(get: {
                        preparation.scriptOverrides.indices.contains(script.id) && !preparation.scriptOverrides[script.id].isEmpty ? preparation.scriptOverrides[script.id] : script.text
                    }, set: { value in
                        if preparation.scriptOverrides.count != 3 { preparation.scriptOverrides = originalScripts.map(\.text) }
                        preparation.scriptOverrides[script.id] = value
                    })).frame(minHeight: 110)
                }
                Button(loc("Regenerate scripts from the fields")) { preparation.scriptOverrides = [] }
            }
        }
    }
    private func save() {
        do { try PlanningStore.save(preparation, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}

private struct SideProjectEditor: View {
    @State var project: SideProject
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var confirmDelete = false
    var body: some View {
        PlanningSheet(title: loc("Side project experiment"), error: error, save: save) {
            Section(loc("Idea and limits")) {
                TextField(loc("Project name"), text: $project.name)
                TextField(loc("Skills and resources"), text: $project.skills, axis: .vertical)
                TextField(loc("Customer, problem and hypothesis"), text: $project.hypothesis, axis: .vertical)
                PlanningNumberField(title: loc("Initial budget limit"), value: $project.budget)
                PlanningNumberField(title: loc("Hours available per week"), value: $project.weeklyHours)
                PlanningNumberField(title: loc("Price per unit or service"), value: $project.price)
                PlanningNumberField(title: loc("Variable cost per unit"), value: $project.unitCost)
                DatePicker(loc("Experiment start"), selection: $project.startedAt, displayedComponents: .date)
            }
            Section(loc("Evidence and your assessment")) {
                TextField(loc("Demand, competition and evidence sources"), text: $project.evidence, axis: .vertical)
                rating(loc("Ease"), $project.ease); rating(loc("Speed"), $project.speed)
                rating(loc("Demand"), $project.demand); rating(loc("Competition"), $project.competition)
                rating(loc("Scalability"), $project.scalability); rating(loc("Risk"), $project.risk)
                TextField(loc("Success criteria after 30 days"), text: $project.successCriteria, axis: .vertical)
            }
            Section(loc("Observed results")) {
                PlanningNumberField(title: loc("Revenue received"), value: $project.actualRevenue)
                PlanningNumberField(title: loc("Costs paid"), value: $project.actualCosts)
                PlanningNumberField(title: loc("Hours spent"), value: $project.actualHours)
                TextField(loc("Results and next decision"), text: $project.results, axis: .vertical)
                PlanningNote(text: loc("Manual project tracking. Avoid counting these figures again as bank transactions."))
            }
            Button(loc("Delete project"), role: .destructive) { confirmDelete = true }
        }
        .confirmationDialog(loc("Delete this project?"), isPresented: $confirmDelete) {
            Button(loc("Delete"), role: .destructive) {
                do {
                    let record = try context.fetch(FetchDescriptor<PlanningRecord>()).first { $0.kind == SideProject.kind && $0.key == project.id.uuidString }
                    if let record { context.delete(record); try context.save() }
                    dismiss()
                } catch { context.rollback(); self.error = loc("Could not save: %@", error.localizedDescription) }
            }
        }
    }
    private func rating(_ title: String, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            Text(loc("Unassessed")).tag(0)
            ForEach(1...5, id: \.self) { Text("\($0)/5").tag($0) }
        }
    }
    private func save() {
        do { try PlanningStore.save(project, key: project.id.uuidString, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
