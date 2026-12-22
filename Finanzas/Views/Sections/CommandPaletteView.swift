import SwiftUI

/// ⌘K: jump to any screen or action by typing a few letters.
struct CommandPaletteView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.openSettings) private var openSettings
    @State private var query = ""
    @State private var selected = 0
    @FocusState private var focused: Bool

    private struct Command: Identifiable {
        let id: String
        let title: String
        let detail: String
        let symbol: String
        let run: () -> Void
    }

    private var commands: [Command] {
        var list: [Command] = []
        func go(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ action: @escaping () -> Void) {
            list.append(Command(id: id, title: title, detail: detail, symbol: symbol, run: action))
        }
        go("add", loc("Add transaction"), "⌘N", "plus.circle") { router.showAddTransaction = true }
        go("import", loc("Import bank statement"), "⌘I", "square.and.arrow.down") { router.showImport = true }
        go("find", loc("Find transactions"), "⌘F", "magnifyingglass") { router.requestSearch() }
        for section in AppSection.allCases {
            go("s-\(section)", section.title, loc("Go to"), section.symbol) { router.selection = section }
        }
        for tab in PlanSubsection.allCases {
            go("p-\(tab.rawValue)", tab.title, AppSection.plan.title, "target") { router.selection = .plan; router.planTab = tab }
        }
        for tab in CommitmentSubsection.allCases {
            go("c-\(tab.rawValue)", tab.title, AppSection.commitments.title, "repeat.circle") { router.selection = .commitments; router.commitmentTab = tab }
        }
        for tab in WealthSubsection.allCases {
            go("w-\(tab.rawValue)", tab.title, AppSection.wealth.title, "chart.line.uptrend.xyaxis") { router.selection = .wealth; router.wealthTab = tab }
        }
        go("notices", loc("Your financial notices"), AppSection.dashboard.title, "bell") { router.selection = .dashboard; router.showDashboardNotices = true }
        go("month", loc("Month summary"), AppSection.dashboard.title, "calendar") { router.showMonthReport = true }
        go("report", loc("Export PDF report…"), "⇧⌘E", "doc.richtext") { router.showReport = true }
        go("settings", loc("Settings"), "⌘,", "gearshape") { openSettings() }
        go("welcome", loc("Welcome guide"), "", "questionmark.circle") { router.showWelcome = true }
        return list
    }

    private var results: [Command] {
        commands.filter { CommandPaletteSearch.matches(query, in: $0.title + " " + $0.detail) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(AppTheme.textSecondary)
                TextField(loc("Go to a screen or run an action…"), text: $query)
                    .textFieldStyle(.plain).font(.title3)
                    .focused($focused)
                    .onSubmit { run(at: selected) }
                    .onKeyPress(.downArrow) { selected = min(selected + 1, max(results.count - 1, 0)); return .handled }
                    .onKeyPress(.upArrow) { selected = max(selected - 1, 0); return .handled }
            }
            .padding(16)
            Divider()
            if results.isEmpty {
                Text(loc("Nothing matches")).foregroundStyle(AppTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, command in
                                Button { run(at: index) } label: { row(command, isSelected: index == selected) }
                                    .buttonStyle(.plain)
                                    .id(command.id)
                                    .accessibilityAddTraits(index == selected ? .isSelected : [])
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: selected) { _, index in
                        if results.indices.contains(index) { proxy.scrollTo(results[index].id) }
                    }
                }
            }
        }
        .frame(width: 520, height: 380)
        .onAppear { focused = true }
        .onChange(of: query) { selected = 0 }
        .onExitCommand { router.showPalette = false }
        .screenBackground()
    }

    private func row(_ command: Command, isSelected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: command.symbol).frame(width: 22).foregroundStyle(AppTheme.accent)
            Text(command.title).foregroundStyle(AppTheme.textPrimary)
            Spacer()
            Text(command.detail).font(.caption).foregroundStyle(AppTheme.textSecondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? AppTheme.accent.opacity(0.18) : .clear))
        .contentShape(Rectangle())
    }

    private func run(at index: Int) {
        guard results.indices.contains(index) else { return }
        let command = results[index]
        router.showPalette = false
        // Let the palette close first so a sheet opened by the command is not swallowed.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { command.run() }
    }
}
