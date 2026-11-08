import SwiftUI

/// Attach to the whole sheet so its actions remain available while a field has focus.
private struct SheetActionsTouchBar: ViewModifier {
    @Environment(AppLockController.self) private var lock: AppLockController?
    let cancelTitle: String
    let confirmTitle: String
    let isDisabled: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    func body(content: Content) -> some View {
        content.touchBar {
            Button(cancelTitle) {
                guard lock?.isLocked != true else { return }
                onCancel()
            }
            .disabled(lock?.isLocked == true)
            Button(confirmTitle) {
                guard !isDisabled, lock?.isLocked != true else { return }
                onConfirm()
            }
            .disabled(isDisabled || lock?.isLocked == true)
            .touchBarItemPrincipal()
        }
    }
}

extension View {
    func financeTouchBar() -> some View { modifier(MainTouchBar()) }

    func sheetActionsTouchBar(cancelTitle: String = loc("Cancel"), confirmTitle: String,
                              isDisabled: Bool = false, onCancel: @escaping () -> Void,
                              onConfirm: @escaping () -> Void) -> some View {
        modifier(SheetActionsTouchBar(cancelTitle: cancelTitle, confirmTitle: confirmTitle,
                                     isDisabled: isDisabled, onCancel: onCancel, onConfirm: onConfirm))
    }
}

private struct MainTouchBar: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(AppLockController.self) private var lock

    private var hasSheet: Bool {
        router.showAddTransaction || router.showImport || router.showReport ||
        router.showWelcome || router.showDashboardNotices
    }

    func body(content: Content) -> some View {
        @Bindable var router = router
        return content.touchBar {
            if lock.isLocked {
                UnlockTouchBarButton()
            } else {
                Picker(loc("Go to section"), selection: $router.selection) {
                    ForEach(AppSection.allCases) { section in
                        Image(systemName: section.symbol)
                            .accessibilityLabel(section.title)
                            .tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(hasSheet)
                Button { perform { router.showAddTransaction = true } } label: {
                    Label(loc("Add transaction"), systemImage: "plus")
                }
                .disabled(hasSheet)
                .touchBarItemPrincipal()
                Button { perform { router.requestSearch() } } label: {
                    Label(loc("Find transactions"), systemImage: "magnifyingglass")
                }
                .labelStyle(.iconOnly)
                .disabled(hasSheet)
                Button { perform { router.showImport = true } } label: {
                    Label(loc("Import bank statement"), systemImage: "square.and.arrow.down")
                }
                .labelStyle(.iconOnly)
                .disabled(hasSheet)
                Button { perform { router.showReport = true } } label: {
                    Label(loc("Export PDF report…"), systemImage: "doc.richtext")
                }
                .labelStyle(.iconOnly)
                .disabled(hasSheet)
            }
        }
    }

    private func perform(_ action: () -> Void) {
        guard !lock.isLocked, !hasSheet else { return }
        action()
    }
}

struct UnlockTouchBarButton: View {
    @Environment(AppLockController.self) private var lock

    var body: some View {
        Button { Task { await lock.unlock() } } label: {
            Label(loc("Unlock"), systemImage: "touchid")
        }
        .disabled(lock.isAuthenticating)
        .touchBarItemPrincipal()
    }
}
