import XCTest
@testable import Abacus

final class AbacusTests: XCTestCase {

    var abacus: Abacus!

    override func setUp() {
        super.setUp()
        abacus = Abacus()
    }

    override func tearDown() {
        abacus = nil
        super.tearDown()
    }

    // MARK: - Basic Arithmetic & Dimensional Analysis

    func testBasicArithmeticAndDerivedUnits() throws {
        // "10 N * 5 m" -> "50 J"
        let result = try abacus.evaluate("10 N * 5 m")
        XCTAssertEqual(result.display, "50 J")
        XCTAssertEqual(result.kind, .scalar)
        XCTAssertEqual(result.scalarValue, 50.0)
        XCTAssertEqual(result.unit, "J")

        // Fast paths agree with full evaluate
        XCTAssertEqual(try abacus.eval("10 N * 5 m"), "50 J")
        XCTAssertEqual(try abacus.scalar("10 N * 5 m"), 50.0)

        // Standard arithmetic
        let standard = try abacus.evaluate("2 + 3 * 4")
        XCTAssertEqual(standard.display, "14")
        XCTAssertEqual(standard.scalarValue, 14.0)
        XCTAssertEqual(standard.kind, .scalar)
        XCTAssertNil(standard.unit)

        // Mathematical constants
        let piResult = try abacus.evaluate("pi * 2")
        XCTAssertEqual(piResult.kind, .scalar)
        if let val = piResult.scalarValue {
            XCTAssertEqual(val, Double.pi * 2, accuracy: 1e-6)
        } else {
            XCTFail("Expected scalar value for pi * 2")
        }
    }

    // MARK: - Lock-Free Shared One-Shot API

    func testSharedOneShotEvaluation() throws {
        XCTAssertEqual(try Abacus.eval("10 N * 5 m"), "50 J")
        XCTAssertEqual(try Abacus.scalar("2 + 3 * 4"), 14.0)

        let res = try Abacus.evaluate("1 km to m")
        XCTAssertEqual(res.display, "1000 m")
        XCTAssertEqual(res.unit, "m")
        XCTAssertEqual(res.scalarValue, 1000.0)

        let lenient = try Abacus.evaluateLenient("50 + 20 +")
        XCTAssertEqual(lenient.display, "70")
    }

    // MARK: - Unit Display Simplification

    func testSameDimensionUnitConsolidation() throws {
        let product = try abacus.evaluate("2 ft * 6 in")
        XCTAssertEqual(product.display, "1 ft^2")
        XCTAssertEqual(product.unit, "ft^2")
        XCTAssertEqual(product.scalarValue, 1.0)

        let volume = try abacus.evaluate("2342km * m^2")
        XCTAssertEqual(volume.unit, "km^3")
        XCTAssertEqual(volume.scalarValue, 0.002342)
    }

    func testExplicitConversionKeepsRequestedUnit() throws {
        let result = try abacus.evaluate("1 km * 1 m to km*m")
        XCTAssertEqual(result.display, "1 km*m")
        XCTAssertEqual(result.unit, "km*m")
        XCTAssertEqual(result.scalarValue, 1.0)
    }

    func testDenominatorOnlyUnitStyles() throws {
        // Default UnitStyle is .mixed (negative exponents for pure reciprocals)
        let mixed = try abacus.evaluate("1 / 5 s to 1/s")
        XCTAssertEqual(mixed.display, "0.2 s^-1")
        XCTAssertEqual(mixed.unit, "s^-1")
        XCTAssertEqual(mixed.scalarValue, 0.2)

        // Fractional UnitStyle renders pure reciprocals as 1/<unit>
        abacus.unitStyle = .fractional
        let fractional = try abacus.evaluate("1 / 5 s to 1/s")
        XCTAssertEqual(fractional.display, "0.2 1/s")
        XCTAssertEqual(fractional.unit, "1/s")
        XCTAssertEqual(fractional.scalarValue, 0.2)

        // Exponential UnitStyle always uses powers
        abacus.unitStyle = .exponential
        XCTAssertEqual(try abacus.eval("3 m/s"), "3 m*s^-1")
    }

    func testCurrencyProductsAreNotConvertedAtExchangeRate() throws {
        try abacus.updateExchangeRates(json: #"{"base": "USD", "rates": {"EUR": 0.5}}"#)
        let result = try abacus.evaluate("5 USD * 3 EUR")
        XCTAssertEqual(result.unit, "USD*EUR")
        XCTAssertEqual(try XCTUnwrap(result.scalarValue), 15.0, accuracy: 1e-9)
    }

    // MARK: - Interval Calculations

    func testIntervalCalculations() throws {
        // "[1 m, 2 m] + 50 cm" -> "[1.5 m, 2.5 m]"
        let intervalResult = try abacus.evaluate("[1 m, 2 m] + 50 cm")
        XCTAssertEqual(intervalResult.display, "[1.5 m, 2.5 m]")
        XCTAssertEqual(intervalResult.kind, .interval)
        XCTAssertNil(intervalResult.scalarValue)

        // Force * Distance interval
        let forceDist = try abacus.evaluate("[10 N, 20 N] * [2 m, 5 m]")
        XCTAssertEqual(forceDist.display, "[20 J, 100 J]")
        XCTAssertEqual(forceDist.kind, .interval)
    }

    // MARK: - Number Bases, Compound Units & Lenient Mode

    func testNumberBasesAndRadixConversions() throws {
        XCTAssertEqual(try abacus.eval("0xFF + 1"), "256")
        XCTAssertEqual(try abacus.eval("0b1010_0101"), "165")
        XCTAssertEqual(try abacus.eval("255 in hex"), "0xff")
        XCTAssertEqual(try abacus.eval("255 in bin"), "0b11111111")
        XCTAssertEqual(try abacus.eval("255 in oct"), "0o377")
    }

    func testLenientEvaluationAndCompoundUnits() throws {
        XCTAssertEqual(try abacus.evalLenient("what is 15% of $84?"), "$12.60")
        XCTAssertEqual(try abacus.evalLenient("1,250,000 * 1.08"), "1350000")
        XCTAssertEqual(try abacus.evalLenient("50 + 20 +"), "70")
        XCTAssertEqual(try abacus.evalLenient("sqrt(144"), "12")

        XCTAssertEqual(
            try abacus.evalCompound("5000 s", units: ["h", "min", "s"]),
            "1 h 23 min 20 s"
        )
    }

    // MARK: - Compiled Expressions (Bytecode VM)

    func testCompiledExpressionEvaluation() throws {
        try abacus.setVariable("x", value: 0.0)
        let expr = try abacus.compile("x^2 + 2*x + 1")
        XCTAssertEqual(expr.source(), "x^2 + 2*x + 1")

        var results = [Double]()
        for x in [0.0, 1.0, 2.0, 3.0] {
            try abacus.setVariable("x", value: x)
            if let val = try abacus.scalar(expr) {
                results.append(val)
            }
        }
        XCTAssertEqual(results, [1.0, 4.0, 9.0, 16.0])
        XCTAssertEqual(try abacus.eval(expr), "16")
    }

    // MARK: - Configuration, Timezones & Formatting

    func testConfigurationAndFormatting() throws {
        abacus.angleMode = .degrees
        XCTAssertEqual(abacus.angleMode, .degrees)
        XCTAssertEqual(try XCTUnwrap(try abacus.scalar("sin(90)")), 1.0, accuracy: 1e-12)

        abacus.thousandsSeparator = true
        XCTAssertTrue(abacus.thousandsSeparator)
        XCTAssertEqual(try abacus.eval("1234567.89"), "1,234,567.89")

        abacus.thousandsSeparator = false
        abacus.notation = .engineering
        XCTAssertEqual(try abacus.eval("45000"), "45e3")
        abacus.notation = .standard

        abacus.decimalPlaces = 2
        XCTAssertEqual(try abacus.eval("10 / 3"), "3.33")
        abacus.decimalPlaces = nil

        abacus.enableCommonSpeedOverrides()
        XCTAssertEqual(try abacus.eval("60 miles per hour"), "60 mph")

        abacus.strictDimensions = true
        XCTAssertThrowsError(try abacus.evaluate("5 m + 5")) { error in
            XCTAssertEqual((error as? AbacusError)?.code, .incompatibleDimensions, "\(error)")
        }
    }

    func testTimezonesAndCityAliases() throws {
        // City / IANA timezone conversion
        let tokyo = try abacus.eval("2026-08-07 14:00 UTC in Tokyo")
        XCTAssertTrue(tokyo.contains("23:00:00"), "Expected 23:00:00 in Tokyo, got: \(tokyo)")

        // Fixed-offset Foundation zone: the same offset all year
        let fixedTZ = try XCTUnwrap(TimeZone(secondsFromGMT: -5 * 3600))
        let tzAbacus = Abacus(timeZone: fixedTZ)
        let localDate = try tzAbacus.evaluate("2026-08-07 10:00")
        XCTAssertEqual(localDate.kind, .date)
        XCTAssertTrue(localDate.display.contains("10:00:00"))
        XCTAssertEqual(localDate.dateTimestamp, 1_786_114_800) // 2026-08-07 15:00 UTC

        // A city name follows daylight saving time: EDT in August, EST in January
        try abacus.setDefaultTimezone("New York")
        let summer = try abacus.eval("2026-08-07 10:00")
        XCTAssertTrue(summer.contains("EDT"), "Expected EDT in August: \(summer)")
        let winter = try abacus.eval("2026-01-07 10:00")
        XCTAssertTrue(winter.contains("EST"), "Expected EST in January: \(winter)")

        // An abbreviation is a fixed offset, so "EST" stays EST in August
        try abacus.setDefaultTimezone("EST")
        let estDate = try abacus.eval("2026-08-07 10:00")
        XCTAssertTrue(estDate.contains("EST"), "Expected EST in output: \(estDate)")
    }

    // MARK: - Editor Helpers (Highlighting & Completions)

    func testHighlightAndCompletions() {
        let spans = abacus.highlight("10 km + 5 m")
        XCTAssertFalse(spans.isEmpty)
        XCTAssertTrue(spans.contains { $0.kind == .number })
        XCTAssertTrue(spans.contains { $0.kind == .unit })
        XCTAssertTrue(spans.contains { $0.kind == .operator })

        let line = "10 km in "
        let completion = abacus.completions(for: line, cursor: line.endIndex)
        XCTAssertEqual(completion.startByte, UInt32(line.utf8.count))
        XCTAssertTrue(completion.items.contains { $0.name == "m" && $0.kind == .unit })
    }

    // MARK: - Currency & Unit Conversions

    func testCurrencyAndUnitConversions() throws {
        // Built-in fallback currency conversion: "$100 in EUR"
        let currencyResult = try abacus.evaluate("$100 in EUR")
        XCTAssertTrue(currencyResult.display.contains("EUR"), "Result should contain EUR: \(currencyResult.display)")
        XCTAssertEqual(currencyResult.kind, .scalar)
        XCTAssertNotNil(currencyResult.scalarValue)

        // Unit conversion: "1 km to m"
        let unitConv = try abacus.evaluate("1 km to m")
        XCTAssertEqual(unitConv.display, "1000 m")
        XCTAssertEqual(unitConv.scalarValue, 1000.0)
        XCTAssertEqual(unitConv.unit, "m")

        // Custom rate injection via JSON
        let ratesJson = """
        {
            "amount": 1.0,
            "base": "USD",
            "date": "2026-10-06",
            "rates": {
                "EUR": 0.50
            }
        }
        """
        try abacus.updateExchangeRates(json: ratesJson)

        let customEur = try abacus.evaluate("100 USD in EUR")
        XCTAssertEqual(customEur.display, "50 EUR")
        XCTAssertEqual(customEur.scalarValue, 50.0)

        // Direct single-currency rate override
        try abacus.setCurrencyRate("EUR", ratePerUSD: 0.25)
        XCTAssertEqual(try abacus.eval("100 USD in EUR"), "25 EUR")

        // CurrencySync endpoint configuration
        XCTAssertEqual(CurrencySync.defaultEndpoint.absoluteString, "https://api.frankfurter.dev/v1/latest?base=USD")
    }

    // MARK: - Error Handling

    func testErrorHandlingOnMalformedSyntax() {
        // Syntax error: unexpected operator
        XCTAssertThrowsError(try abacus.evaluate("10 + * 5")) { error in
            XCTAssertTrue(error is AbacusError)
        }

        // Incompatible physical dimensions: length + time
        XCTAssertThrowsError(try abacus.evaluate("10 m + 5 s")) { error in
            XCTAssertEqual((error as? AbacusError)?.code, .incompatibleDimensions, "\(error)")
        }

        // Unclosed interval bracket
        XCTAssertThrowsError(try abacus.evaluate("[1 m, 2 m")) { error in
            XCTAssertTrue(error is AbacusError)
        }

        // Unknown unit or identifier
        XCTAssertThrowsError(try abacus.evaluate("foo + 1")) { error in
            let error = error as? AbacusError
            XCTAssertEqual(error?.code, .unknownUnit)
            XCTAssertEqual(error?.detail, "foo")
        }

        // Unknown function
        XCTAssertThrowsError(try abacus.evaluate("notafunc(5)")) { error in
            let error = error as? AbacusError
            XCTAssertEqual(error?.code, .unknownFunction)
            XCTAssertEqual(error?.detail, "notafunc")
        }
    }

    // MARK: - Variables & Reset

    func testVariableAssignmentAndReset() throws {
        // Variable assignment
        let assignResult = try abacus.evaluate("radius = 5 m")
        XCTAssertEqual(assignResult.display, "5 m")

        // Usage in subsequent evaluation
        let area = try abacus.evaluate("pi * radius^2")
        XCTAssertEqual(area.unit, "m^2")
        XCTAssertNotNil(area.scalarValue)

        // Reset variables back to constants
        abacus.resetVariables()

        // Variable should now be reset and no longer resolve
        XCTAssertThrowsError(try abacus.evaluate("radius")) { error in
            XCTAssertTrue(error is AbacusError)
        }
    }

    // MARK: - Actor Session & Concurrency

    func testAbacusSessionActorAndConcurrentReads() async throws {
        let session = AbacusSession()

        let res1 = try await session.evaluate("10 N * 5 m")
        XCTAssertEqual(res1.display, "50 J")

        let scalarVal = try await session.scalar("100 + 200")
        XCTAssertEqual(scalarVal, 300.0)

        try await session.setVariable("x", value: 0.0)
        let compiled = try await session.compile("x * 10")
        try await session.setVariable("x", value: 7.0)
        let compiledVal = try await session.scalar(compiled)
        XCTAssertEqual(compiledVal, 70.0)

        // Concurrent read-only evaluations on a single shared Abacus instance (RwLock)
        let sharedInstance = Abacus()
        try await withThrowingTaskGroup(of: Double?.self) { group in
            for i in 1...20 {
                group.addTask {
                    try sharedInstance.scalar("\(i) * 10")
                }
            }

            var sum = 0.0
            for try await val in group {
                sum += val ?? 0.0
            }
            XCTAssertEqual(sum, 2100.0, accuracy: 1e-9)
        }
    }
}
