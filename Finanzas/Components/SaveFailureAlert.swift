import SwiftUI

/// Shows the alert for `ModelContext.saveOrRollback` failures in whichever window it is applied to.
private struct SaveFailureAlert: ViewModifier {
    @State private var message: String?

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .finanzasSaveFailed)) { message = $0.object as? String }
            .alert(loc("Your changes were not saved"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(loc("OK"), role: .cancel) {}
            } message: { Text(message ?? "") }
    }
}

extension View {
    func saveFailureAlert() -> some View { modifier(SaveFailureAlert()) }
}
