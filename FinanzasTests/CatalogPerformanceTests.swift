import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Catalog matching performance")
struct CatalogPerformanceTests {
    /// Reference behavior before preparing immutable catalog patterns.
    private func referenceMerchant(_ text: String) -> MerchantCatalog.Merchant? {
        MerchantCatalog.merchants.first { entry in
            entry.patterns.contains { pattern in
                let p = MerchantCatalog.tokenized(pattern)
                guard !p.isEmpty else { return false }
                let padded = " " + text + " "
                return padded.contains(" " + p + (p.count <= 4 ? " " : ""))
            }
        }
    }

    @Test func preparedCatalogPreservesPriorityAndWordBoundaries() {
        var samples = ["APPLE.COM/BILL", "AMAZON PRIME", "UBER EATS", "MEDIA MARKT", "DIAZ", "BPX", "UNKNOWN SHOP"]
        for merchant in MerchantCatalog.merchants {
            for pattern in merchant.patterns {
                samples.append(contentsOf: [pattern, "PAGO \(pattern) ES", "X\(pattern)", "\(pattern)S"])
            }
        }
        for sample in samples {
            let text = MerchantCatalog.tokenized(sample)
            let expected = referenceMerchant(text)
            let actual = MerchantCatalog.merchant(in: text)
            #expect(actual?.name == expected?.name)
            #expect(actual?.category == expected?.category)
        }
        #expect(!MerchantCatalog.matches("ANYTHING", pattern: "..."))
        #expect(MerchantCatalog.matches("CAFE LOCAL", pattern: "café"))
        #expect(!MerchantCatalog.matches("CAFETERIA", pattern: "café"))
    }

    @Test func syntheticLookupBenchmark() {
        // Synthetic descriptions only; timings are informational, never a flaky pass/fail limit.
        let samples = (0..<500).map { "PAGO COMERCIO DESCONOCIDO \($0)" }
        _ = MerchantCatalog.merchant(in: samples[0]) // Exclude one-time catalog preparation.
        let clock = ContinuousClock()
        var previous: [String?] = []
        let before = clock.measure { previous = samples.map { referenceMerchant($0)?.name } }
        var current: [String?] = []
        let after = clock.measure { current = samples.map { MerchantCatalog.merchant(in: $0)?.name } }
        #expect(current == previous)
        print("Synthetic catalog lookup (500 descriptions): reference \(before), prepared \(after)")
    }
}
