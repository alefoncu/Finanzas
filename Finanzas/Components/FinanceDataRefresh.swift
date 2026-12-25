import SwiftUI
import SwiftData

/// Refresh derived values after saves, not by hashing every model on every layout pass.
/// Coalescing also lets @Query receive the saved data before we read it. The task is
/// cancelled when the screen disappears or a newer save/filter change arrives.
private struct FinanceDataRefresh<ID: Hashable>: ViewModifier {
    let id: ID
    let refresh: () -> Void
    @State private var revision = 0
    @State private var hasRefreshed = false
    @Environment(\.scenePhase) private var scenePhase

    private struct Key: Hashable {
        let id: ID
        let revision: Int
    }

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in
                revision &+= 1
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                revision &+= 1
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { revision &+= 1 }
            }
            .task(id: Key(id: id, revision: revision)) {
                // The first pass runs at once: waiting would flash zeros and empty states.
                if hasRefreshed {
                    do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
                }
                guard !Task.isCancelled else { return }
                refresh()
                hasRefreshed = true
            }
    }
}

extension View {
    func refreshOnFinanceSave<ID: Hashable>(id: ID, perform refresh: @escaping () -> Void) -> some View {
        modifier(FinanceDataRefresh(id: id, refresh: refresh))
    }
}
