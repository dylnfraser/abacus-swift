// Structured date results: instant, timezone and whether a time was given. Shared by
// AbacusTests and AbacusLiteTests (Tests/AbacusLiteTests/DateResultTests.swift is a symlink).
import Foundation
import XCTest
#if ABACUS_LITE
@testable import AbacusLite
#else
@testable import Abacus
#endif

final class DateResultTests: XCTestCase {

    func testTomorrowAtNineHasInstantZoneAndTime() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        let abacus = Abacus(timeZone: zone)
        let result = try abacus.evaluate("tomorrow at 9am")
        XCTAssertEqual(result.kind, .date)
        XCTAssertTrue(result.hasTime)
        let date = try XCTUnwrap(result.date)
        let resultZone = try XCTUnwrap(result.timeZone)
        XCTAssertEqual(resultZone.secondsFromGMT(for: date), zone.secondsFromGMT(for: date))

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        XCTAssertEqual(calendar.component(.hour, from: date), 9)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date())!
        XCTAssertTrue(calendar.isDate(date, inSameDayAs: tomorrow))
    }

    func testWholeDaysAreDistinguishedFromExplicitTimes() throws {
        let abacus = Abacus(timeZone: TimeZone(identifier: "Europe/Paris")!)
        XCTAssertFalse(try abacus.evaluate("tomorrow").hasTime)
        XCTAssertTrue(try abacus.evaluate("tomorrow at noon").hasTime)
        XCTAssertTrue(try abacus.evaluate("tomorrow at midnight").hasTime)
        XCTAssertFalse(try abacus.evaluate("2026-07-01").hasTime)
        XCTAssertTrue(try abacus.evaluate("2026-07-01 00:00").hasTime)
    }

    func testZoneFollowsDaylightSaving() throws {
        let abacus = Abacus()
        let summer = try abacus.evaluate("2026-07-01 12:00 New York")
        XCTAssertEqual(summer.dateUtcOffsetSeconds, -4 * 3600)
        XCTAssertEqual(summer.dateTimeZoneName, "EDT")
        let winter = try abacus.evaluate("2026-01-01 12:00 New York")
        XCTAssertEqual(winter.dateUtcOffsetSeconds, -5 * 3600)
        XCTAssertEqual(winter.dateTimeZoneName, "EST")
    }

    func testFloatingDatesAndOtherKindsHaveNoZone() throws {
        let abacus = Abacus()
        let floating = try abacus.evaluate("2026-07-01 12:00")
        XCTAssertNil(floating.timeZone)
        XCTAssertTrue(floating.hasTime)
        let scalar = try abacus.evaluate("5 m")
        XCTAssertNil(scalar.timeZone)
        XCTAssertNil(scalar.dateHasTime)
        XCTAssertFalse(scalar.hasTime)
    }
}
