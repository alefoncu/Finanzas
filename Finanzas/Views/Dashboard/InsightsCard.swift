import SwiftUI
import SwiftData

struct InsightsCard: View {
    let insights: [Insight]
    @Environment(\.modelContext) private var context

    @AppStorage("dismissedRecurringSuggestions") private var dismissedRaw = ""
    private var dismissedKeys: Set<String> { Set(dismissedRaw.split(separator: "\n").map(String.init)) }

    private var visibleInsights: [Insight] {
        insights.filter { insight in
            guard let candidate = insight.recurringCandidate else { return true }
            return !dismissedKeys.contains(candidate.key)
        }
    }

    @State private var confirmed = Set<String>()
    @State private var saveError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: loc("Insights"))
            FinanceCard(padding: 14) {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(visibleInsights) { insight in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: insight.symbol)
                                .foregroundStyle(tint(insight.tone))
                                .frame(width: 24)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 8) {
                                Text(insight.text)
                                    .font(.subheadline)
                                    .foregroundStyle(AppTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let candidate = insight.recurringCandidate {
                                    if confirmed.contains(candidate.key) {
                                        Label(loc("Recurring payment confirmed"), systemImage: "checkmark.circle.fill")
                                            .font(.footnote).foregroundStyle(AppTheme.positive)
                                    } else {
                                        ViewThatFits(in: .horizontal) {
                                            HStack(spacing: 10) { candidateActions(candidate) }
                                            VStack(alignment: .leading, spacing: 8) { candidateActions(candidate) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .alert(loc("Could not save recurring payment"), isPresented: Binding(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) {
            Button(loc("OK"), role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    @ViewBuilder
    private func candidateActions(_ candidate: RecurringCandidate) -> some View {
        Button(loc("Confirm as recurring")) { confirm(candidate) }
            .buttonStyle(SecondaryButtonStyle())
        Button(loc("Reject")) {
            dismissedRaw = dismissedKeys.union([candidate.key]).sorted().joined(separator: "\n")
        }
        .buttonStyle(.bordered)
        .help(loc("Dismiss suggestion"))
    }

    private func tint(_ tone: Insight.Tone) -> Color {
        switch tone {
        case .neutral: return AppTheme.textSecondary
        case .positive: return AppTheme.positive
        case .attention: return AppTheme.accent
        }
    }

    private func confirm(_ candidate: RecurringCandidate) {
        do {
            // Re-check persisted data so reopening a popup cannot create a duplicate.
            let existing = try context.fetch(FetchDescriptor<RecurringPayment>())
            guard !existing.contains(where: { $0.merchantKey == candidate.key }) else {
                confirmed.insert(candidate.key)
                return
            }
            let payment = RecurringPayment(
                merchantKey: candidate.key, name: candidate.name, amount: candidate.typicalAmount,
                category: candidate.category, dayOfMonth: candidate.dayOfMonth
            )
            payment.intervalMonths = candidate.intervalMonths
            payment.monthOfYear = Calendar.current.component(.month, from: candidate.lastDate)
            context.insert(payment)
            do {
                try context.save()
                confirmed.insert(candidate.key)
            } catch {
                context.delete(payment)
                throw error
            }
        } catch {
            saveError = error.localizedDescription
        }
    }
}
