import SwiftUI
import AppKit

// Hallmark · native component · system controls and typography.
// Pre-emit critique: P5 H5 E4 S5 R5 V4.

extension View {
    /// Section-specific controls override the main fallback only while their view is on screen.
    func financeTouchBar(context: String = "main", items: [TouchBarItem] = [],
                         primary: TouchBarButton? = nil, principal: String? = nil,
                         isPresented: Bool = false) -> some View {
        modifier(ApplicationTouchBar(context: context, items: items, primary: primary,
                                     principal: principal, isPresented: isPresented))
    }

    func sheetActionsTouchBar(cancelTitle: String = loc("Cancel"), confirmTitle: String,
                              isDisabled: Bool = false, items: [TouchBarItem] = [],
                              onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void) -> some View {
        modifier(SheetActionsTouchBar(cancelTitle: cancelTitle, confirmTitle: confirmTitle,
                                     isDisabled: isDisabled, items: items,
                                     onCancel: onCancel, onConfirm: onConfirm))
    }

    func unlockTouchBar() -> some View { modifier(LockedTouchBar()) }

    /// Import and other workflows can provide their own controls without inheriting navigation.
    func workflowTouchBar(id: String, items: [TouchBarItem], principal: String? = nil) -> some View {
        modifier(WorkflowTouchBar(id: id, items: items, principal: principal))
    }
}

private struct ApplicationTouchBar: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(AppLockController.self) private var lock
    let context: String
    let items: [TouchBarItem]
    let primary: TouchBarButton?
    let principal: String?
    let isPresented: Bool

    private var blocked: Bool {
        isPresented || router.showAddTransaction || router.showImport || router.showReport ||
        router.showWelcome || router.showDashboardNotices
    }

    func body(content: Content) -> some View {
        content.modifier(TouchBarPresentation(configuration: lock.isLocked ? lockedConfiguration(lock) : configuration))
    }

    private var configuration: TouchBarConfiguration {
        let sections = AppSection.allCases
        let navigation = TouchBarItem.popover(
            id: "navigation", title: "", symbol: router.selection.symbol, label: loc("Go to section"),
            items: [.segments(TouchBarSegments(
                id: "sections", label: loc("Go to section"),
                options: sections.map { TouchBarSegment(title: $0.title, symbol: $0.symbol) },
                selected: sections.firstIndex(of: router.selection) ?? 0,
                select: { router.selection = sections[$0] }))])
        let add = TouchBarItem.button(primary ?? TouchBarButton(
            id: "new", title: loc("Add"), symbol: "plus", label: loc("Add transaction"),
            prominent: true, action: { router.showAddTransaction = true }))
        let search = TouchBarItem.button(TouchBarButton(
            id: "search", title: "", symbol: "magnifyingglass", label: loc("Find transactions"), action: router.requestSearch))
        let importFile = TouchBarItem.button(TouchBarButton(
            id: "import", title: "", symbol: "square.and.arrow.down", label: loc("Import bank statement"),
            action: { router.showImport = true }))
        let report = TouchBarItem.button(TouchBarButton(
            id: "report", title: "", symbol: "doc.richtext", label: loc("Export PDF report…"),
            action: { router.showReport = true }))
        let lockButton = TouchBarItem.button(TouchBarButton(
            id: "lock", title: "", symbol: "lock", label: loc("Lock Finanzas"), enabled: lock.isEnabled, action: lock.lockNow))
        let contextual = context != "main"
        var defaults = ["navigation"] + items.map(\.id) + ["space", add.id]
        if context == "transactions" || router.selection == .dashboard { defaults += ["search"] }
        defaults += ["typing"]
        return TouchBarConfiguration(
            id: contextual ? "context.\(context)" : "main", priority: contextual ? 10 : 0,
            items: [navigation] + items + [add, search, importFile, report, lockButton],
            defaults: defaults, principal: principal ?? (items.isEmpty ? add.id : items.first?.id),
            customizable: true, enabled: !blocked,
            canPerform: { !lock.isLocked && !blocked })
    }
}

private struct SheetActionsTouchBar: ViewModifier {
    @Environment(AppLockController.self) private var lock: AppLockController?
    let cancelTitle: String
    let confirmTitle: String
    let isDisabled: Bool
    let items: [TouchBarItem]
    let onCancel: () -> Void
    let onConfirm: () -> Void

    private var compactConfirmTitle: String {
        let saveTitles = [loc("Save transaction"), loc("Save changes"), loc("Save loan"), loc("Save investment"), loc("Save rule")]
        return saveTitles.contains(confirmTitle) ? loc("Save") : confirmTitle
    }

    func body(content: Content) -> some View {
        let actions = TouchBarItem.group(id: "actions", label: confirmTitle, items: [
            .button(TouchBarButton(id: "cancel", title: cancelTitle, action: onCancel)),
            .button(TouchBarButton(id: "confirm", title: compactConfirmTitle, label: confirmTitle,
                                  enabled: !isDisabled, prominent: true, action: onConfirm))
        ], alertStyle: true)
        let configuration = TouchBarConfiguration(
            id: "sheet", priority: 30, items: items + [actions],
            defaults: items.map(\.id) + ["typing", "space", "actions"], principal: "actions",
            enabled: lock?.isLocked != true, canPerform: { lock?.isLocked != true })
        content.modifier(TouchBarPresentation(configuration: configuration))
    }
}

private struct WorkflowTouchBar: ViewModifier {
    @Environment(AppLockController.self) private var lock: AppLockController?
    let id: String
    let items: [TouchBarItem]
    let principal: String?

    func body(content: Content) -> some View {
        content.modifier(TouchBarPresentation(configuration: TouchBarConfiguration(
            id: id, priority: 30, items: items, defaults: items.map(\.id), principal: principal,
            enabled: lock?.isLocked != true, canPerform: { lock?.isLocked != true })))
    }
}

private struct LockedTouchBar: ViewModifier {
    @Environment(AppLockController.self) private var lock
    func body(content: Content) -> some View {
        content.modifier(TouchBarPresentation(configuration: lockedConfiguration(lock)))
    }
}

@MainActor
private func lockedConfiguration(_ lock: AppLockController) -> TouchBarConfiguration {
    TouchBarConfiguration(id: "locked", priority: 100, items: [
        .button(TouchBarButton(id: "unlock", title: loc("Unlock"), symbol: "touchid",
                              enabled: !lock.isAuthenticating, prominent: true,
                              action: { Task { await lock.unlock() } }))
    ], defaults: ["space", "unlock", "space"], principal: "unlock", suppressesTyping: true)
}

/// Month navigation is a single native segmented control: previous · current period · next.
func touchBarPeriod(id: String = "period", title: String, enabled: Bool = true,
                    label: String = loc("Month"), previousTitle: String = loc("Previous month"),
                    nextTitle: String = loc("Next month"), previous: @escaping () -> Void, current: @escaping () -> Void,
                    next: @escaping () -> Void) -> TouchBarItem {
    .segments(TouchBarSegments(id: id, label: label, options: [
        TouchBarSegment(title: previousTitle, symbol: "chevron.left"),
        TouchBarSegment(title: title),
        TouchBarSegment(title: nextTitle, symbol: "chevron.right")
    ], selected: -1, enabled: enabled, select: { index in
        if index == 0 { previous() } else if index == 1 { current() } else { next() }
    }))
}

/// Visibility follows SwiftUI navigation, including views retained underneath a pushed detail screen.
private struct TouchBarPresentation: ViewModifier {
    let configuration: TouchBarConfiguration
    @State private var visible = false
    func body(content: Content) -> some View {
        content.background {
            NativeTouchBarHost(configuration: configuration, isActive: visible).frame(width: 0, height: 0)
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
    }
}

/// Editing changes the same draft as the screen, including category/type validation.
func transactionTouchBarItems(draft: Binding<TransactionDraft>) -> [TouchBarItem] {
    let types = TransactionType.allCases
    let categories = FinanceCategory.selectableCategories(for: draft.wrappedValue.type)
    return [
        .segments(TouchBarSegments(id: "transactionType", label: loc("Type"),
            options: types.map { TouchBarSegment(title: $0.displayName) },
            selected: types.firstIndex(of: draft.wrappedValue.type) ?? 0,
            select: { draft.wrappedValue.setType(types[$0]) })),
        .popover(id: "category", title: "", symbol: draft.wrappedValue.category.symbolName, label: loc("Category"), items: [
            .scrubber(TouchBarSegments(id: "categories", label: loc("Category"),
                options: categories.map { TouchBarSegment(title: $0.pickerName(for: draft.wrappedValue.type)) },
                selected: categories.firstIndex(of: draft.wrappedValue.category) ?? -1,
                select: { draft.wrappedValue.choose(categories[$0]) }))
        ])
    ]
}
