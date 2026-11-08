import Foundation

struct SalaryScript: Identifiable {
    var id: Int
    var title: String
    var text: String
}

enum IncomeGrowthTemplates {
    static func salary(_ preparation: SalaryPreparation) -> [SalaryScript] {
        let role = preparation.role.isEmpty ? loc("my role") : preparation.role
        let achievements = preparation.achievements.isEmpty ? loc("[add measurable achievements]") : preparation.achievements
        let target = preparation.targetAnnualGross > 0 ? CurrencyFormatter.string(preparation.targetAnnualGross) : loc("[annual gross target]")
        let alternatives = preparation.alternatives.isEmpty ? loc("a bonus, training, flexibility or a review in 90 days") : preparation.alternatives
        let scripts = [
            SalaryScript(id: 0, title: loc("Request a raise"), text: loc("I would like to review my compensation for %@. My recent results include: %@. I would like to discuss an annual gross salary of %@. What would be needed to agree on that level?", role, achievements, target)),
            SalaryScript(id: 1, title: loc("Respond to an offer"), text: loc("Thank you for the offer for %@. Based on the responsibilities and my experience, I would like to discuss %@ gross per year. My supporting results are: %@. Is there room to adjust the proposal?", role, target, achievements)),
            SalaryScript(id: 2, title: loc("When there is no budget"), text: loc("I understand the budget constraint. Could we agree on measurable milestones and a review in 90 days? In the meantime, I would like to explore %@. Can we put the next steps and review date in writing?", alternatives))
        ]
        return scripts.map { script in
            var result = script
            if preparation.scriptOverrides.indices.contains(script.id), !preparation.scriptOverrides[script.id].isEmpty {
                result.text = preparation.scriptOverrides[script.id]
            }
            return result
        }
    }

    static var rehearsal: [String] { [loc("15 min: choose three measurable results."), loc("15 min: check comparable market evidence and its date."), loc("20 min: rehearse the request and likely objections."), loc("10 min: decide alternatives and the next review date.")] }
    static var projectSteps: [String] { [loc("Days 1–7: define a customer, a problem and a testable hypothesis."), loc("Days 8–14: gather demand and competition evidence from real conversations."), loc("Days 15–21: test a small offer within your time and money limits."), loc("Days 22–30: record results and decide whether to continue, change or stop.")] }

    static func projectMargin(_ project: SideProject) -> Double { project.price - project.unitCost }
    static func breakEvenUnits(_ project: SideProject) -> Int? {
        let margin = projectMargin(project)
        let units = margin > 0 ? (project.budget / margin).rounded(.up) : .infinity
        return units.isFinite && units < Double(Int.max) ? Int(units) : nil
    }
}
