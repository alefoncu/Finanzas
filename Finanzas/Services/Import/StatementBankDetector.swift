import Foundation

/// Guesses which bank produced a file, from its column titles, preamble and file name.
enum StatementBankDetector {
    static let knownBanks = ["BBVA", "Revolut"]

    static func detect(table: SpreadsheetTable, fileName: String) -> String? {
        let name = MerchantCatalog.tokenized(fileName)
        let headers = Set(table.headers.map(ColumnDetector.normalizeHeader))
        let preamble = MerchantCatalog.tokenized(table.preamble.flatMap { $0 }.joined(separator: " "))

        // Revolut exports: Type, Product, Started Date, Completed Date, Description, Amount, Fee, Currency, State, Balance.
        let revolutSignals = ["started date", "completed date", "fecha de inicio", "fecha de finalizacion", "product", "producto", "state"]
        if headers.intersection(revolutSignals).count >= 2 || MerchantCatalog.matches(name, pattern: "REVOLUT") { return "Revolut" }

        // BBVA exports: F.Valor, Fecha, Concepto, Movimiento, Importe, Divisa, Disponible, Observaciones.
        let bbvaSignals = ["f valor", "fecha valor", "disponible", "observaciones", "movimiento", "concepto"]
        if MerchantCatalog.matches(name, pattern: "BBVA") || MerchantCatalog.matches(preamble, pattern: "BBVA")
            || (headers.contains("f valor") && headers.contains("disponible"))
            || headers.intersection(bbvaSignals).count >= 4
            || headers.isSuperset(of: ["reason", "movement", "amount", "currency"]) { return "BBVA" }
        return nil
    }
}
