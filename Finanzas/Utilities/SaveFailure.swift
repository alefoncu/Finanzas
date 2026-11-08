import Foundation
import SwiftData

extension Notification.Name {
    /// Posted (main thread) when a save fails and its changes were discarded. `object` is the localized message.
    static let finanzasSaveFailed = Notification.Name("finanzas.saveFailed")
}

extension ModelContext {
    /// Saves; if that fails, discards the pending changes (so the screen shows what is really stored),
    /// records it in the diagnostic log and tells the user. Returns whether the save succeeded.
    @discardableResult
    func saveOrRollback(_ area: String) -> Bool {
        do {
            try save()
            return true
        } catch {
            rollback()
            ErrorLog.shared.record(.error, area, "Could not save changes.", error: error)
            let message = loc("Could not save: %@", error.localizedDescription)
            if Thread.isMainThread {
                NotificationCenter.default.post(name: .finanzasSaveFailed, object: message)
            } else {
                DispatchQueue.main.async { NotificationCenter.default.post(name: .finanzasSaveFailed, object: message) }
            }
            return false
        }
    }
}
