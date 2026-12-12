import XCTest
@testable import AbacusLite

final class AbacusLiteTests: XCTestCase {

    func testLiteCoreUnitsCurrenciesDatesAndLenient() throws {
        let abacus = Abacus()

        // Units & derived units
        XCTAssertEqual(try abacus.eval("10 N * 5 m"), "50 J")
        XCTAssertEqual(try abacus.eval("1 km to m"), "1000 m")

        // Currencies & number scales
        try abacus.setCurrencyRate("EUR", ratePerUSD: 0.5)
        XCTAssertEqual(try abacus.eval("100 USD in EUR"), "50 EUR")
        XCTAssertEqual(try abacus.eval("$3 million"), "$3000000")

        // Dates & city timezones
        let tokyo = try abacus.eval("2026-08-07 14:00 UTC in Tokyo")
        XCTAssertTrue(tokyo.contains("23:00:00"), "Expected 23:00:00, got: \(tokyo)")

        // Number bases, lenient mode & compound units
        XCTAssertEqual(try abacus.eval("255 in hex"), "0xff")
        XCTAssertEqual(try abacus.evalLenient("what is 15% of $84?"), "$12.60")
        XCTAssertEqual(try abacus.evalLenient("50 + 20 +"), "70")
        XCTAssertEqual(
            try abacus.evalCompound("5000 s", units: ["h", "min", "s"]),
            "1 h 23 min 20 s"
        )

        // Formatting
        abacus.thousandsSeparator = true
        XCTAssertEqual(try abacus.eval("1234567.89"), "1,234,567.89")

        // Lock-free shared one-shot
        XCTAssertEqual(try Abacus.eval("2 + 3 * 4"), "14")
        XCTAssertEqual(try Abacus.scalar("10 N * 5 m"), 50.0)
    }

    func testLiteSessionAndCompiled() async throws {
        let session = AbacusSession()
        try await session.setVariable("x", value: 0.0)
        let expr = try await session.compile("x * 2 + 1")
        try await session.setVariable("x", value: 5.0)
        let val = try await session.scalar(expr)
        XCTAssertEqual(val, 11.0)
    }
}
