// Regression tests for the Abacus-swift audit fixes.
import Foundation
import XCTest
@testable import Abacus

final class AuditFixTests: XCTestCase {

    // MARK: - Panics

    func testInvertedHighlightSpanHasNoRange() {
        let span = HighlightSpan(start: 5, end: 2, kind: .number)
        XCTAssertNil(span.range(in: "1234567"))
        XCTAssertNil(span.nsRange(in: "1234567"))
    }

    func testPanicBecomesInternalError() {
        struct RustPanic: LocalizedError {
            var errorDescription: String? { "index out of bounds" }
        }
        XCTAssertThrowsError(try bridged { throw RustPanic() }) { error in
            let error = error as? AbacusError
            XCTAssertEqual(error?.code, .internalError)
            XCTAssertEqual(error?.message, "Internal error: index out of bounds")
        }
    }

    // MARK: - Time zones (items 3, 4, 5)

    /// The UTC instant of `components` interpreted as wall-clock time in `zone`, per Foundation.
    private func foundationInstant(_ zone: TimeZone, _ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let date = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
        return date.timeIntervalSince1970
    }

    /// Asserts that a bare date evaluated with `zone` as the default lands on the same instant
    /// Foundation computes, in both summer and winter.
    private func assertMatchesFoundation(
        _ zone: TimeZone,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let abacus = Abacus(timeZone: zone)
        for (month, label) in [(1, "winter"), (7, "summer")] {
            let result = try abacus.evaluate("2026-\(month < 10 ? "0" : "")\(month)-15 12:00")
            XCTAssertEqual(
                result.dateTimestamp,
                foundationInstant(zone, 2026, month, 15, 12),
                "\(zone.identifier) \(label): \(result.display)",
                file: file,
                line: line
            )
        }
    }

    func testNamedIANAZoneFollowsDaylightSaving() throws {
        let newYork = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        try assertMatchesFoundation(newYork)

        let abacus = Abacus(timeZone: newYork)
        XCTAssertTrue(try abacus.eval("2026-07-15 12:00").contains("EDT"))
        XCTAssertTrue(try abacus.eval("2026-01-15 12:00").contains("EST"))
    }

    func testIANAZonesMatchedByTransitions() throws {
        // Not in the engine's name table, so the Swift side reads their transitions from
        // Foundation and the engine matches them to a rule.
        for id in ["Europe/Stockholm", "America/Halifax", "Australia/Adelaide", "Europe/Kyiv"] {
            try assertMatchesFoundation(try XCTUnwrap(TimeZone(identifier: id)))
        }
    }

    func testZonesWithoutDaylightSaving() throws {
        for id in ["America/Phoenix", "Asia/Kolkata", "Australia/Brisbane", "UTC"] {
            try assertMatchesFoundation(try XCTUnwrap(TimeZone(identifier: id)))
        }
        try assertMatchesFoundation(try XCTUnwrap(TimeZone(secondsFromGMT: 5 * 3600 + 45 * 60)))
    }

    func testCurrentTimeZone() throws {
        let current = TimeZone.current
        guard DaylightSavingTransitions(current) == nil
            || current.nextDaylightSavingTimeTransition == nil
            || (try? AbacusEngine().setDefaultTimezone(timezone: current.identifier)) != nil
            || DaylightSavingTransitions(current).map({ observed in
                (try? AbacusEngine().setDefaultTimezoneWithDaylightSaving(
                    standardName: observed.standardName,
                    standardOffsetMinutes: observed.standardOffsetMinutes,
                    daylightName: observed.daylightName,
                    year: observed.year,
                    daylightStartUtc: observed.start,
                    daylightEndUtc: observed.end
                )) != nil
            }) == true
        else {
            throw XCTSkip("\(current.identifier) uses daylight-saving rules the engine doesn't have")
        }
        try assertMatchesFoundation(current)
    }

    func testSessionAndSetterUseRealRules() async throws {
        let newYork = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let session = AbacusSession(timeZone: newYork)
        let summer = try await session.evaluate("2026-07-15 12:00")
        XCTAssertEqual(summer.dateTimestamp, foundationInstant(newYork, 2026, 7, 15, 12))

        let abacus = Abacus()
        abacus.setDefaultTimezone(newYork)
        XCTAssertEqual(
            try abacus.evaluate("2026-01-15 12:00").dateTimestamp,
            foundationInstant(newYork, 2026, 1, 15, 12)
        )
        abacus.setDefaultTimezone(nil as TimeZone?)
        XCTAssertEqual(try abacus.evaluate("2026-01-15 12:00").dateTimestamp, 1_768_478_400)
    }

    func testUnsupportedRulesFallBackWithoutCrashing() throws {
        // Chile's rules match none of the engine's; this falls back to today's offset.
        let santiago = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        let abacus = Abacus(timeZone: santiago)
        XCTAssertEqual(try abacus.evaluate("2026-01-15 12:00").kind, .date)
    }

    // MARK: - Engine fixes (items 6, 21, 22)

    func testCalendarUnitSequencesAdd() throws {
        let abacus = Abacus()
        let result = try abacus.evaluate("1 year 2 months")
        XCTAssertEqual(result.unit, "mo")
        XCTAssertEqual(try XCTUnwrap(result.scalarValue), 14, accuracy: 1e-9)
        XCTAssertEqual(try abacus.eval("2026-01-31 + 1 year 2 months"), try abacus.eval("2026-01-31 + 14 months"))
        XCTAssertThrowsError(try abacus.eval("30 min 1 h"))
    }

    func testNegativeAndHugeCompoundBreakdowns() throws {
        let abacus = Abacus()
        XCTAssertEqual(try abacus.evalCompound("-5000 s", units: ["h", "min", "s"]), "-1 h 23 min 20 s")
        XCTAssertThrowsError(try abacus.evalCompound("1e300 s", units: ["h", "min", "s"]))
    }

    func testBareConversionWordsAreErrors() throws {
        let abacus = Abacus()
        for expr in ["to days", "to h", "as EST"] {
            XCTAssertThrowsError(try abacus.eval(expr), expr)
        }
        XCTAssertEqual(try abacus.evaluate("in 3 days").kind, .date)
    }

    // MARK: - Setter validation (items 8, 9, 10)

    private func assertInvalidArgument(
        _ body: @autoclosure () throws -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertThrowsError(try body(), file: file, line: line) { error in
            XCTAssertEqual((error as? AbacusError)?.code, .invalidArgument, "\(error)", file: file, line: line)
        }
    }

    func testSetCurrencyRateValidates() throws {
        let abacus = Abacus()
        try abacus.setCurrencyRate("EUR", ratePerUSD: 0.5)
        XCTAssertEqual(try abacus.eval("100 USD in EUR"), "50 EUR")

        assertInvalidArgument(try abacus.setCurrencyRate("USD", ratePerUSD: 2))
        assertInvalidArgument(try abacus.setCurrencyRate("XYZ", ratePerUSD: 1))
        assertInvalidArgument(try abacus.setCurrencyRate("m", ratePerUSD: 1))
        for bad in [0, -1, .nan, .infinity, 1e-320, 1e308 * 10] as [Double] {
            assertInvalidArgument(try abacus.setCurrencyRate("EUR", ratePerUSD: bad))
        }
        // Rejected rates leave the previous rate in place.
        XCTAssertEqual(try abacus.eval("100 USD in EUR"), "50 EUR")

        // The JSON path rejects the whole payload (the engine reports implausible rates itself).
        let tiny = #"{"amount": 1.0, "base": "USD", "date": "2026-10-06", "rates": {"EUR": 0.25, "GBP": 1e-320}}"#
        XCTAssertThrowsError(try abacus.updateExchangeRates(json: tiny)) { XCTAssertTrue($0 is AbacusError) }
        XCTAssertEqual(try abacus.eval("100 USD in EUR"), "50 EUR")
    }

    func testSetVariableValidates() async throws {
        let abacus = Abacus()
        try abacus.setVariable("rate_2", value: 3)
        XCTAssertEqual(try abacus.scalar("rate_2 * 2"), 6)

        for name in ["m", "km", "sin", "in", "now", "2x", "a b", "", "x-y"] {
            assertInvalidArgument(try abacus.setVariable(name, value: 1))
        }
        for value in [Double.nan, .infinity, -.infinity] {
            assertInvalidArgument(try abacus.setVariable("x", value: value))
        }
        // "m" still means meters.
        XCTAssertEqual(try abacus.eval("1 km to m"), "1000 m")

        let session = AbacusSession()
        do {
            try await session.setVariable("m", value: 1)
            XCTFail("Expected an error")
        } catch let error as AbacusError where error.code == .invalidArgument {
            // expected
        }
    }

    func testTimezoneOffsetRange() throws {
        let engine = AbacusEngine()
        XCTAssertNoThrow(try engine.setDefaultTimezoneOffset(name: "X", offsetMinutes: 14 * 60))
        for offset: Int32 in [.max, .min, 14 * 60 + 1, -14 * 60 - 1] {
            XCTAssertThrowsError(try engine.setDefaultTimezoneOffset(name: "X", offsetMinutes: offset))
        }
        XCTAssertThrowsError(try engine.setDefaultTimezoneOffset(name: "", offsetMinutes: 0))
    }

    // MARK: - Assignments (item 16)

    func testLenientAssignments() throws {
        let abacus = Abacus()
        XCTAssertEqual(try abacus.evalLenient("x = 7"), "7")
        XCTAssertEqual(try abacus.scalar("x * 2"), 14)
        XCTAssertEqual(try abacus.evaluateLenient("y = 50 + 20 +").display, "70")
        XCTAssertEqual(try abacus.scalar("y"), 70)
    }

    func testSharedEngineRejectsAssignmentsClearly() {
        for call in [
            { _ = try Abacus.evaluate("x = 5") },
            { _ = try Abacus.eval("x = 5") },
            { _ = try Abacus.scalar("x = 5") },
            { _ = try Abacus.evaluateLenient("x = 5") },
        ] as [() throws -> Void] {
            XCTAssertThrowsError(try call()) { error in
                XCTAssertEqual((error as? AbacusError)?.code, .assignmentNotSupported)
            }
        }
        XCTAssertEqual(try Abacus.scalar("1 + 1"), 2)
    }

    // MARK: - Errors (items 17, 29)

    func testErrorsCarryLocationsAndSwiftStyleCodes() throws {
        let abacus = Abacus()
        let expr = "5 m + 3 s"
        for call in [
            { _ = try abacus.evaluate(expr) },
            { _ = try abacus.eval(expr) },
            { _ = try abacus.scalar(expr) },
            { _ = try Abacus.eval(expr) },
        ] as [() throws -> Void] {
            XCTAssertThrowsError(try call()) { error in
                guard let error = error as? AbacusError else {
                    return XCTFail("Expected AbacusError, got \(error)")
                }
                XCTAssertEqual(error.code, .incompatibleDimensions)
                XCTAssertEqual(error.range(in: expr).map { String(expr[$0]) }, "+")
                XCTAssertEqual(error.nsRange(in: expr), NSRange(location: 4, length: 1))
                XCTAssertEqual(error.note, "m + s")
                XCTAssertFalse(error.localizedDescription.isEmpty)
            }
        }

        // Locations are byte offsets but convert correctly past multi-byte characters.
        let unicode = "20 °C + 5 µs + 3 s"
        XCTAssertThrowsError(try abacus.eval(unicode)) { error in
            let error = error as? AbacusError
            XCTAssertNotNil(error?.byteRange)
            XCTAssertEqual(error?.range(in: unicode).map { String(unicode[$0]) }, "+")
        }

        do {
            try abacus.eval("foo + 1")
            XCTFail("Expected an error")
        } catch let error as AbacusError where error.code == .unknownUnit {
            XCTAssertEqual(error.detail, "foo")
        }
    }

    // MARK: - Result fields (item 18)

    func testDateResultFields() throws {
        let abacus = Abacus()
        let date = try abacus.evaluate("2026-08-07 14:00 UTC")
        XCTAssertEqual(date.kind, .date)
        XCTAssertEqual(date.dateTimestamp, 1_786_111_200)
        XCTAssertEqual(date.date, Date(timeIntervalSince1970: 1_786_111_200))
        XCTAssertNil(date.scalarValue)

        let scalar = try abacus.evaluate("5 m")
        XCTAssertNil(scalar.date)
        XCTAssertNil(scalar.lowValue)
    }

    func testIntervalResultFields() throws {
        let abacus = Abacus()
        let interval = try abacus.evaluate("[1 m, 2 m] + 50 cm")
        XCTAssertEqual(interval.kind, .interval)
        XCTAssertEqual(interval.lowValue, 1.5)
        XCTAssertEqual(interval.highValue, 2.5)
        XCTAssertEqual(interval.unit, "m")
    }

    // MARK: - Editor offsets (items 19, 24, 25)

    func testHighlightRangesWithNonASCII() {
        let abacus = Abacus()
        let line = "20 °C + 5 µm + 3 € + 🙂"
        let spans = abacus.highlight(line)
        let texts = spans.compactMap { $0.range(in: line).map { String(line[$0]) } }
        XCTAssertTrue(texts.contains("°C"), "\(texts)")
        XCTAssertTrue(texts.contains("µm"), "\(texts)")
        XCTAssertEqual(texts.count, spans.count, "every span converts")

        let attributed = NSMutableAttributedString(string: line)
        for span in spans {
            let range = try? XCTUnwrap(span.nsRange(in: line))
            XCTAssertNotNil(range)
            if let range {
                XCTAssertLessThanOrEqual(NSMaxRange(range), attributed.length)
            }
        }
    }

    func testCompletionOffsets() {
        let abacus = Abacus()
        let line = "5 € in "
        let atEnd = abacus.completions(for: line, cursor: line.endIndex)
        XCTAssertEqual(atEnd.startIndex(in: line), line.endIndex)
        XCTAssertNotNil(atEnd.replacementRange(in: line, cursor: line.endIndex))

        // "€" is bytes 2..<5; an offset inside it snaps back to its start rather than the line end.
        let inside = abacus.completions(for: line, cursorByte: 3)
        let atStart = abacus.completions(for: line, cursorByte: 2)
        XCTAssertEqual(inside, atStart)

        // Huge offsets clamp to the end.
        XCTAssertEqual(abacus.completions(for: line, cursorByte: .max), atEnd)
    }

    func testHugeFormattingValuesClamp() {
        let abacus = Abacus()
        abacus.decimalPlaces = Int.max
        abacus.significantFigures = Int.max
        abacus.decimalPlaces = -5
        XCTAssertEqual(abacus.decimalPlaces, 0)
    }

    // MARK: - Concurrency

    func testConcurrentWriters() async throws {
        let abacus = Abacus()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for i in 0..<50 {
                group.addTask {
                    try abacus.setVariable("v\(i)", value: Double(i))
                    _ = try abacus.evaluate("w\(i) = \(i) m")
                    _ = try abacus.scalar("v\(i) * 2")
                }
            }
            try await group.waitForAll()
        }
        for i in 0..<50 {
            XCTAssertEqual(try abacus.scalar("v\(i)"), Double(i))
            XCTAssertEqual(try abacus.evaluate("w\(i)").scalarValue, Double(i))
        }
    }

    // MARK: - CurrencySync (item 23)

    private func mockedSession(status: Int, body: Data) -> URLSession {
        MockURLProtocol.respond(status: status, body: body)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }

    func testCurrencySyncSuccess() async throws {
        let json = #"{"amount": 1.0, "base": "USD", "date": "2026-10-06", "rates": {"EUR": 0.5}}"#
        let abacus = Abacus()
        try await abacus.syncCurrencyRates(session: mockedSession(status: 200, body: Data(json.utf8)))
        XCTAssertEqual(try abacus.eval("100 USD in EUR"), "50 EUR")
    }

    func testCurrencySyncHTTPError() async throws {
        do {
            _ = try await CurrencySync.fetchLatestRates(session: mockedSession(status: 503, body: Data()))
            XCTFail("Expected an error")
        } catch let error as CurrencySyncError {
            XCTAssertEqual(error, .httpStatus(503))
            XCTAssertNotNil(error.errorDescription)
        }
    }

    func testCurrencySyncSizeCap() async throws {
        let body = Data(repeating: UInt8(ascii: " "), count: 2048)
        do {
            _ = try await CurrencySync.fetchLatestRates(
                session: mockedSession(status: 200, body: body),
                maxResponseBytes: 1024
            )
            XCTFail("Expected an error")
        } catch let error as CurrencySyncError {
            XCTAssertEqual(error, .responseTooLarge(limit: 1024))
        }
    }

    func testCurrencySyncRejectsBadRates() async throws {
        let json = #"{"amount": 1.0, "base": "USD", "date": "2026-10-06", "rates": {"EUR": -1}}"#
        let abacus = Abacus()
        do {
            try await abacus.syncCurrencyRates(session: mockedSession(status: 200, body: Data(json.utf8)))
            XCTFail("Expected an error")
        } catch is AbacusError {
            XCTAssertEqual(try abacus.eval("100 USD in EUR"), try Abacus().eval("100 USD in EUR"), "rates unchanged")
        }
    }
}

/// Serves a canned response to every request.
final class MockURLProtocol: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var status = 200
    nonisolated(unsafe) private static var body = Data()

    static func respond(status: Int, body: Data) {
        lock.lock()
        defer { lock.unlock() }
        self.status = status
        self.body = body
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lock.lock()
        let (status, body) = (Self.status, Self.body)
        Self.lock.unlock()
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
