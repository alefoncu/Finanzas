import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

struct DailyMarketPricesTests {
    @Test func ignoresCurrentDayAndNullCloses() throws {
        let data = Data(#"{"chart":{"result":[{"meta":{"currency":"USD"},"timestamp":[86400,172800,259200],"indicators":{"quote":[{"close":[12,null,99]}]}}]}}"#.utf8)
        let result = try DailyMarketPrices.decode(data, now: Date(timeIntervalSince1970: 260000))
        #expect(result.price == 12)
        #expect(result.currency == "USD")
        #expect(result.date == Date(timeIntervalSince1970: 86400))
    }
    @Test func rejectsInvalidPrices() {
        let data = Data(#"{"chart":{"result":[{"meta":{"currency":"EUR"},"timestamp":[86400],"indicators":{"quote":[{"close":[-1]}]}}]}}"#.utf8)
        #expect(throws: (any Error).self) { try DailyMarketPrices.decode(data, now: Date(timeIntervalSince1970: 260000)) }
    }
}
