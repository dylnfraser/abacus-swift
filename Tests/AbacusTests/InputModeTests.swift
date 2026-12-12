// Opt-in input modes: decimal commas and duration input. Shared by AbacusTests and
// AbacusLiteTests (Tests/AbacusLiteTests/InputModeTests.swift is a symlink to this file).
import Foundation
import XCTest
#if ABACUS_LITE
@testable import AbacusLite
#else
@testable import Abacus
#endif

final class InputModeTests: XCTestCase {

    // MARK: - Decimal commas

    func testDecimalCommasAreOptIn() throws {
        let abacus = Abacus()
        XCTAssertEqual(abacus.decimalSeparator, .period)
        XCTAssertEqual(try abacus.eval("1.5 + 2.5"), "4")
        XCTAssertThrowsError(try abacus.eval("1,5 + 2,5"))

        abacus.decimalSeparator = .comma
        XCTAssertEqual(abacus.decimalSeparator, .comma)
        XCTAssertEqual(try abacus.eval("1,5 + 2,5"), "4")
        XCTAssertEqual(try abacus.evaluateLenient("1,5 + 2,5 +").display, "4")
        XCTAssertEqual(try abacus.eval("1.234,5 * 2"), "2469")
        #if !ABACUS_LITE
        XCTAssertEqual(try abacus.eval("max(1,5; 2,5)"), "2.5")  // `max` is not in Lite
        #endif
        // A `.` that is not a thousands group is an error, not a guess.
        XCTAssertThrowsError(try abacus.eval("1.5 + 2.5")) { error in
            XCTAssertEqual((error as? AbacusError)?.code, .invalidNumber)
        }

        abacus.decimalSeparator = .period
        XCTAssertEqual(try abacus.eval("1.5 + 2.5"), "4")
    }

    func testSessionDecimalSeparator() async throws {
        let session = AbacusSession()
        await session.setDecimalSeparator(.comma)
        let separator = await session.decimalSeparator()
        XCTAssertEqual(separator, .comma)
        let result = try await session.eval("1,5 + 2,5")
        XCTAssertEqual(result, "4")
    }

    // MARK: - Duration input

    func testDurationInputReadsMAsMinutes() throws {
        let abacus = Abacus()
        XCTAssertFalse(abacus.durationInput)
        XCTAssertEqual(try abacus.eval("5 m"), "5 m")

        abacus.durationInput = true
        XCTAssertTrue(abacus.durationInput)
        XCTAssertEqual(try abacus.eval("1h 30m"), "90 min")
        XCTAssertEqual(try abacus.eval("1h 30m in s"), "5400 s")
        XCTAssertEqual(try abacus.eval("1h30m"), "90 min")
        XCTAssertEqual(try abacus.eval("30m 1h"), "90 min")
        XCTAssertEqual(try abacus.evaluate("1h 30m in s").scalarValue, 5400)

        abacus.durationInput = false
        XCTAssertEqual(try abacus.eval("5 m"), "5 m")
    }

    func testSessionDurationInput() async throws {
        let session = AbacusSession()
        await session.setDurationInput(true)
        let enabled = await session.durationInput()
        XCTAssertTrue(enabled)
        let result = try await session.eval("1h 30m in s")
        XCTAssertEqual(result, "5400 s")
    }
}
