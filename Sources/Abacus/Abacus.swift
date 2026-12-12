// This file is shared by the `Abacus` and `AbacusLite` targets (Sources/AbacusLite/Abacus.swift is a
// symlink to it). `ABACUS_LITE` is defined for the lite target; wrap full-only APIs in
// `#if !ABACUS_LITE`.
import Foundation
#if ABACUS_LITE
@_exported import AbacusLiteRS
#else
@_exported import AbacusRS
#endif

// MARK: - Swift Concurrency Conformances

extension CalculationResult: @unchecked Sendable, CustomStringConvertible {
    public var description: String {
        display
    }

    /// The instant of a `.date` result, or `nil` for other kinds.
    ///
    /// Dates written without a timezone (and with no default timezone set) are read as UTC.
    public var date: Date? {
        dateTimestamp.map { Date(timeIntervalSince1970: $0) }
    }

    /// The timezone of a `.date` result at its instant, as a fixed UTC offset (daylight saving
    /// included, so a New York date in July is UTC-4). `nil` for dates without a timezone and
    /// for other kinds; `dateTimeZoneName` has the label (`"EDT"`).
    public var timeZone: TimeZone? {
        dateUtcOffsetSeconds.flatMap { TimeZone(secondsFromGMT: Int($0)) }
    }

    /// Whether a `.date` result has a time of day (`"tomorrow at 9am"`, `"now"`) rather than
    /// being a whole day (`"tomorrow"`). `false` for other kinds.
    public var hasTime: Bool {
        dateHasTime ?? false
    }
}

extension ResultKind: @unchecked Sendable {}
extension CompiledExpression: @unchecked Sendable {}
extension AngleMode: @unchecked Sendable {}
extension DecimalSeparator: @unchecked Sendable {}
extension Notation: @unchecked Sendable {}
extension UnitStyle: @unchecked Sendable {}
extension DateFormat: @unchecked Sendable {}
extension WeekendDays: @unchecked Sendable {}
extension AbacusErrorCode: @unchecked Sendable {}
#if !ABACUS_LITE
extension IntervalStyle: @unchecked Sendable {}
extension HighlightKind: @unchecked Sendable {}
extension HighlightSpan: @unchecked Sendable {}
extension CompletionKind: @unchecked Sendable {}
extension CompletionItem: @unchecked Sendable {}
extension CompletionResult: @unchecked Sendable {}
#endif

// MARK: - Errors

/// An error thrown by `Abacus` and `AbacusSession`.
///
/// Match on ``code``:
///
/// ```swift
/// do {
///     try abacus.eval("5 m + 3 s")
/// } catch let error as AbacusError where error.code == .incompatibleDimensions {
///     let underline = error.range(in: "5 m + 3 s")   // the "+"
/// }
/// ```
public struct AbacusError: Error, Equatable, Sendable, CustomStringConvertible, LocalizedError {
    public typealias Code = AbacusErrorCode

    /// What went wrong.
    public let code: Code
    /// The offending unit, function, token, or value, when the error names one.
    public let detail: String?
    /// Human-readable description.
    public let message: String
    /// UTF-8 byte offsets of the part of the expression the error refers to, when known.
    /// Use ``range(in:)`` or ``nsRange(in:)`` to convert.
    public let byteRange: Range<Int>?
    /// Extra context, such as the units on both sides of a failed operation (`"m + s"`).
    public let note: String?

    public var description: String { message }
    public var errorDescription: String? { message }

    init(_ error: AbacusFfiError) {
        switch error {
        case let .Failure(code, detail, message, span, note):
            self.code = code
            self.detail = detail
            self.message = message
            self.note = note
            if let span, span.start <= span.end {
                self.byteRange = Int(span.start)..<Int(span.end)
            } else {
                self.byteRange = nil
            }
        }
    }

    /// The location of the error in `source` (the expression that was evaluated), or `nil` if
    /// the engine did not report one.
    public func range(in source: String) -> Range<String.Index>? {
        byteRange.flatMap { utf8Range($0, in: source) }
    }

    /// The location of the error in `source` as an `NSRange` (UTF-16), for `NSAttributedString`
    /// and `NSTextStorage`.
    public func nsRange(in source: String) -> NSRange? {
        range(in: source).map { NSRange($0, in: source) }
    }
}

/// Runs an FFI call, translating its error into ``AbacusError``.
@inline(__always)
func bridged<T>(_ body: () throws -> T) throws -> T {
    do {
        return try body()
    } catch let error as AbacusFfiError {
        throw AbacusError(error)
    }
}

// MARK: - UTF-8 Offset Helpers

/// Converts a UTF-8 byte range into a `String.Index` range, or `nil` if it is out of bounds or
/// does not fall on Unicode scalar boundaries.
func utf8Range(_ bytes: Range<Int>, in string: String) -> Range<String.Index>? {
    guard let lower = utf8Index(bytes.lowerBound, in: string),
          let upper = utf8Index(bytes.upperBound, in: string)
    else { return nil }
    return lower..<upper
}

/// Converts a UTF-8 byte offset into a `String.Index`, or `nil` if it is out of bounds or falls
/// inside a multi-byte character.
func utf8Index(_ offset: Int, in string: String) -> String.Index? {
    let utf8 = string.utf8
    guard offset >= 0,
          let index = utf8.index(utf8.startIndex, offsetBy: offset, limitedBy: utf8.endIndex),
          index.samePosition(in: string.unicodeScalars) != nil
    else { return nil }
    return index
}

/// Clamps a Swift `Int` into the `UInt32` range the engine uses for counts and offsets.
@inline(__always)
func clampedUInt32(_ value: Int) -> UInt32 {
    UInt32(clamping: value)
}

#if !ABACUS_LITE
extension HighlightSpan {
    /// This span as a range of `source` (the string passed to `highlight(_:)`).
    public func range(in source: String) -> Range<String.Index>? {
        utf8Range(Int(start)..<Int(end), in: source)
    }

    /// This span as an `NSRange` (UTF-16) of `source`, for `NSAttributedString` and `NSTextStorage`.
    public func nsRange(in source: String) -> NSRange? {
        range(in: source).map { NSRange($0, in: source) }
    }
}

extension CompletionResult {
    /// Where the replacement text begins in `line` (the string passed to `completions`).
    public func startIndex(in line: String) -> String.Index? {
        utf8Index(Int(startByte), in: line)
    }

    /// The range of `line` a chosen completion replaces: from ``startIndex(in:)`` to `cursor`.
    public func replacementRange(in line: String, cursor: String.Index) -> Range<String.Index>? {
        guard let start = startIndex(in: line), start <= cursor else { return nil }
        return start..<cursor
    }
}
#endif

// MARK: - Engine Helpers Shared by Abacus and AbacusSession

extension AbacusEngine {
    /// Sets the default timezone from a Foundation `TimeZone` so that daylight saving time
    /// follows the zone's rules (EDT in summer, EST in winter) instead of freezing today's offset.
    ///
    /// 1. Zones the engine knows by IANA name (`America/New_York`) are passed by identifier.
    /// 2. Zones without daylight saving (`Asia/Kolkata`, `America/Phoenix`, fixed-offset zones)
    ///    use their constant offset, which is exact.
    /// 3. Other zones pass this year's transitions from Foundation's tz database; the engine maps
    ///    them onto its US/Canada, Europe, Australia, New Zealand or Egypt rule.
    /// 4. Zones whose rules match none of those (Chile, Israel, Lord Howe Island, …) fall back to
    ///    the offset in effect now, which will be an hour off for part of the year.
    func setDefaultTimezone(foundation timeZone: TimeZone?) {
        guard let timeZone else {
            try? setDefaultTimezone(timezone: nil)
            return
        }
        if (try? setDefaultTimezone(timezone: timeZone.identifier)) != nil {
            return
        }
        if let observed = DaylightSavingTransitions(timeZone) {
            let applied: Void? = try? setDefaultTimezoneWithDaylightSaving(
                standardName: observed.standardName,
                standardOffsetMinutes: observed.standardOffsetMinutes,
                daylightName: observed.daylightName,
                year: observed.year,
                daylightStartUtc: observed.start,
                daylightEndUtc: observed.end
            )
            if applied != nil {
                return
            }
        }
        let name = timeZone.abbreviation() ?? timeZone.identifier
        let offsetMinutes = Int32(clamping: timeZone.secondsFromGMT() / 60)
        try? setDefaultTimezoneOffset(name: name, offsetMinutes: offsetMinutes)
    }
}

/// A zone's daylight-saving period in the current year, read from Foundation's tz database.
struct DaylightSavingTransitions {
    let year: Int32
    let standardName: String
    let standardOffsetMinutes: Int32
    let daylightName: String
    /// UTC seconds since the epoch. For southern-hemisphere zones `start` is after `end`.
    let start: Int64
    let end: Int64

    /// `nil` if the zone has no daylight saving time this year.
    init?(_ timeZone: TimeZone, at now: Date = Date()) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let year = calendar.component(.year, from: now)
        guard let yearStart = calendar.date(from: DateComponents(year: year, month: 1, day: 1)),
              let nextYearStart = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)),
              let first = timeZone.nextDaylightSavingTimeTransition(after: yearStart),
              let second = timeZone.nextDaylightSavingTimeTransition(after: first),
              second < nextYearStart
        else { return nil }
        // Northern hemisphere: the year's first transition starts daylight saving.
        let (start, end) = timeZone.isDaylightSavingTime(for: first) ? (first, second) : (second, first)
        let standardSeconds = timeZone.secondsFromGMT(for: end)
        guard timeZone.secondsFromGMT(for: start) - standardSeconds == 3600 else { return nil }
        self.year = Int32(year)
        self.standardOffsetMinutes = Int32(standardSeconds / 60)
        self.standardName = timeZone.abbreviation(for: end) ?? timeZone.identifier
        self.daylightName = timeZone.abbreviation(for: start) ?? timeZone.identifier
        self.start = Int64(start.timeIntervalSince1970.rounded())
        self.end = Int64(end.timeIntervalSince1970.rounded())
    }
}

// MARK: - Abacus (Thread-Safe Wrapper)

/// High-level, thread-safe Swift wrapper for the Abacus mathematical evaluation engine.
///
/// Wraps the underlying Rust `AbacusEngine` (backed by a read-write lock so concurrent
/// read-only evaluations, highlighting, and completions run in parallel) and provides
/// an idiomatic Swift interface supporting arithmetic, dimensional analysis, interval
/// calculations, dates/timezones, compiled bytecode evaluation, and currency conversions.
///
/// In `AbacusLite`, stats, distributions, financial functions, intervals, significant figures,
/// and the editor helpers are omitted for a minimal binary footprint.
///
/// All methods throw ``AbacusError``.
public final class Abacus: @unchecked Sendable {
    private let engine: AbacusEngine

    /// Creates a new `Abacus` instance pre-configured with standard physical units,
    /// mathematical constants (`pi`, `e`, `tau`, `phi`), and currency conversions.
    ///
    /// Dates and `now`/`today` default to UTC unless configured via `setDefaultTimezone(_:)`
    /// or ``init(timeZone:)``.
    public init() {
        self.engine = AbacusEngine()
    }

    /// Creates a new `Abacus` instance configured with the given Foundation `TimeZone`
    /// as its default timezone for `now`, `today`, and bare dates/times.
    ///
    /// Daylight saving time follows the zone's rules for each date, not the offset in effect
    /// when the instance was created.
    public convenience init(timeZone: TimeZone) {
        self.init()
        setDefaultTimezone(timeZone)
    }

    // MARK: - Lock-Free One-Shot Evaluation
    //
    // The shared engine is read-only: assignments (`x = 5`) throw `.assignmentNotSupported`.
    // Create an `Abacus` instance to define variables.

    /// Evaluates an expression using the process-wide shared standard engine without
    /// allocating an engine instance or acquiring any lock.
    @discardableResult
    public static func evaluate(_ expr: String) throws -> CalculationResult {
        try bridged { try evaluateShared(expr: expr) }
    }

    /// Evaluates an expression to its display string using the process-wide shared standard engine.
    @discardableResult
    public static func eval(_ expr: String) throws -> String {
        try bridged { try evalShared(expr: expr) }
    }

    /// Evaluates an expression to its raw scalar number using the process-wide shared standard
    /// engine, skipping string formatting.
    public static func scalar(_ expr: String) throws -> Double? {
        try bridged { try evalScalarShared(expr: expr) }
    }

    /// Leniently evaluates an expression as-you-type using the process-wide shared standard engine.
    @discardableResult
    public static func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try bridged { try evalLenientShared(expr: expr) }
    }

    // MARK: - Evaluation

    /// Evaluates a mathematical expression or variable assignment string.
    ///
    /// - Parameter expr: The expression to evaluate (e.g. `"10 N * 5 m"`, `"[1 m, 2 m] + 50 cm"`, `"x = 10"`).
    /// - Returns: A `CalculationResult` containing display string, kind, raw scalar number, and unit.
    /// - Throws: ``AbacusError`` if evaluation or parsing fails.
    @discardableResult
    public func evaluate(_ expr: String) throws -> CalculationResult {
        try bridged { try engine.evaluate(expr: expr) }
    }

    /// Evaluates a mathematical expression and returns the human-readable display string.
    ///
    /// Uses a fast path that skips separate unit marshaling across FFI.
    ///
    /// - Parameter expr: The expression to evaluate.
    /// - Returns: Formatted result string (e.g. `"50 J"`).
    @discardableResult
    public func eval(_ expr: String) throws -> String {
        try bridged { try engine.evalDisplay(expr: expr) }
    }

    /// Evaluates a mathematical expression expected to produce a scalar number.
    ///
    /// Uses a fast path that skips display string formatting entirely.
    ///
    /// - Parameter expr: The expression to evaluate.
    /// - Returns: The raw numeric scalar value if present, or `nil`.
    public func scalar(_ expr: String) throws -> Double? {
        try bridged { try engine.evalScalar(expr: expr) }
    }

    /// Lenient "as-you-type" evaluation for live launcher/calculator UIs: strips conversational
    /// filler (`"what is 15% of $84?"`), removes thousands commas, auto-closes unmatched
    /// parentheses/brackets, and trims incomplete trailing operators (`"50 + 20 +"` -> `70`).
    /// Assignments (`"x = 50 + 20 +"`) define a variable.
    @discardableResult
    public func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try bridged { try engine.evaluateLenient(expr: expr) }
    }

    /// Lenient "as-you-type" evaluation returning only the formatted display string.
    @discardableResult
    public func evalLenient(_ expr: String) throws -> String {
        try bridged { try engine.evalLenientDisplay(expr: expr) }
    }

    /// Evaluates `expr` as a scalar and formats it broken down across `units`
    /// (e.g., `evalCompound("5000 s", units: ["h", "min", "s"])` -> `"1 h 23 min 20 s"`).
    public func evalCompound(_ expr: String, units: [String]) throws -> String {
        try bridged { try engine.evalCompound(expr: expr, units: units) }
    }

    // MARK: - Compiled Expressions (Bytecode VM)

    /// Compiles an expression once for fast repeated evaluation via the bytecode VM.
    public func compile(_ expr: String) throws -> CompiledExpression {
        try bridged { try engine.compile(expr: expr) }
    }

    /// Evaluates a previously compiled expression against the engine's current variables and settings.
    @discardableResult
    public func evaluate(_ compiled: CompiledExpression) throws -> CalculationResult {
        try bridged { try engine.evaluateCompiled(compiled: compiled) }
    }

    /// Evaluates a previously compiled expression and returns its formatted display string.
    @discardableResult
    public func eval(_ compiled: CompiledExpression) throws -> String {
        try bridged { try engine.evalCompiledDisplay(compiled: compiled) }
    }

    /// Evaluates a previously compiled expression and returns its raw scalar value without string formatting.
    public func scalar(_ compiled: CompiledExpression) throws -> Double? {
        try bridged { try engine.evalCompiledScalar(compiled: compiled) }
    }

    #if !ABACUS_LITE
    // MARK: - Editor Helpers (Highlighting & Completions)

    /// Returns sorted, non-overlapping spans for theme-agnostic syntax highlighting.
    ///
    /// Span offsets are UTF-8 bytes; use `HighlightSpan.range(in:)` or `nsRange(in:)` to colour text.
    public func highlight(_ expr: String) -> [HighlightSpan] {
        engine.highlight(expr: expr)
    }

    /// Returns dimension-aware tab-completion candidates at the given UTF-8 byte offset.
    ///
    /// Offsets inside a multi-byte character snap back to the start of that character; offsets
    /// past the end are treated as the end of the line.
    public func completions(for line: String, cursorByte: UInt32) -> CompletionResult {
        engine.completions(line: line, cursorByte: cursorByte)
    }

    /// Returns dimension-aware tab-completion candidates at the given `String.Index`.
    public func completions(for line: String, cursor: String.Index) -> CompletionResult {
        let byteOffset = clampedUInt32(line.utf8.distance(from: line.startIndex, to: cursor))
        return engine.completions(line: line, cursorByte: byteOffset)
    }
    #endif

    // MARK: - Variables & Currencies

    /// Sets a dimensionless scalar variable directly without parsing, keeping compiled expressions valid.
    ///
    /// - Throws: ``AbacusError`` with code `.invalidArgument` if `name` is not an identifier
    ///   (letters, digits, `_`), is a reserved word, or names a unit or function, or if `value`
    ///   is NaN or infinite.
    public func setVariable(_ name: String, value: Double) throws {
        try bridged { try engine.setVariableScalar(name: name, value: value) }
    }

    /// Removes a single variable by name.
    public func removeVariable(_ name: String) {
        engine.removeVariable(name: name)
    }

    /// Removes all variables including standard mathematical constants.
    public func clearVariables() {
        engine.clearVariables()
    }

    /// Resets user-defined variables back to standard mathematical constants (`pi`, `e`, `tau`, `phi`).
    public func resetVariables() {
        engine.resetVariables()
    }

    /// Updates currency exchange rates from a Frankfurter-formatted JSON string.
    ///
    /// - Parameter json: JSON string containing a `"rates"` dictionary.
    /// - Throws: ``AbacusError`` if the JSON is malformed or any rate is not a positive, finite
    ///   number. No rate is changed in that case.
    public func updateExchangeRates(json: String) throws {
        try bridged { try engine.updateExchangeRates(jsonRates: json) }
    }

    /// Sets the exchange rate for a single currency code in units per 1 USD (e.g. `"EUR"`, `0.86`).
    ///
    /// - Throws: ``AbacusError`` with code `.invalidArgument` for `"USD"`, unsupported codes, and
    ///   rates that are not positive, finite numbers.
    public func setCurrencyRate(_ code: String, ratePerUSD: Double) throws {
        try bridged { try engine.setCurrencyRate(code: code, ratePerUsd: ratePerUSD) }
    }

    /// Asynchronously fetches live exchange rates from the Frankfurter API and updates the engine.
    ///
    /// - Parameters:
    ///   - url: Custom API endpoint URL (defaults to `https://api.frankfurter.dev/v1/latest?base=USD`).
    ///   - session: `URLSession` instance to use for network requests.
    /// - Throws: ``CurrencySyncError`` for HTTP failures, or ``AbacusError`` for invalid rates.
    public func syncCurrencyRates(
        from url: URL = CurrencySync.defaultEndpoint,
        session: URLSession = .shared
    ) async throws {
        let json = try await CurrencySync.fetchLatestRates(from: url, session: session)
        try updateExchangeRates(json: json)
    }

    // MARK: - Configuration

    public var angleMode: AngleMode {
        get { engine.angleMode() }
        set { engine.setAngleMode(mode: newValue) }
    }

    public var notation: Notation {
        get { engine.notation() }
        set { engine.setNotation(notation: newValue) }
    }

    public var unitStyle: UnitStyle {
        get { engine.unitStyle() }
        set { engine.setUnitStyle(style: newValue) }
    }

    public var thousandsSeparator: Bool {
        get { engine.thousandsSeparator() }
        set { engine.setThousandsSeparator(enabled: newValue) }
    }

    public var decimalPlaces: Int? {
        get { engine.decimalPlaces().map(Int.init) }
        set { engine.setDecimalPlaces(places: newValue.map(clampedUInt32)) }
    }

    #if !ABACUS_LITE
    public var significantFigures: Int? {
        get { engine.significantFigures().map(Int.init) }
        set { engine.setSignificantFigures(sigFigs: newValue.map(clampedUInt32)) }
    }

    public var followSignificantFigures: Bool {
        get { engine.followSignificantFigures() }
        set { engine.setFollowSignificantFigures(enabled: newValue) }
    }
    #endif

    public var strictDimensions: Bool {
        get { engine.strictDimensions() }
        set { engine.setStrictDimensions(strict: newValue) }
    }

    public var autoDerivedUnits: Bool {
        get { engine.autoDerivedUnits() }
        set { engine.setAutoDerivedUnits(enabled: newValue) }
    }

    public var implicitMultiplication: Bool {
        get { engine.implicitMultiplication() }
        set { engine.setImplicitMultiplication(enabled: newValue) }
    }

    public var snapCancellation: Bool {
        get { engine.snapCancellation() }
        set { engine.setSnapCancellation(enabled: newValue) }
    }

    /// How decimals are written in input: `.period` (`1.5`, the default) or `.comma` (`1,5`,
    /// with `.` grouping thousands as in `1.234,5`). With `.comma`, a `,` between two digits is
    /// always a decimal comma, so separate function arguments with `;` (`max(1,5; 2,5)`) or a
    /// comma followed by a space. Results are always displayed with a `.` decimal point.
    public var decimalSeparator: DecimalSeparator {
        get { engine.decimalSeparator() }
        set { engine.setDecimalSeparator(separator: newValue) }
    }

    /// Duration input for timer fields: `m` means minutes and adjacent durations add, so
    /// `1h 30m` is 90 minutes (`1h 30m in s` is 5400 s). Off by default, so `m` is metres.
    public var durationInput: Bool {
        get { engine.durationInput() }
        set { engine.setDurationInput(enabled: newValue) }
    }

    #if !ABACUS_LITE
    public var intervalStyle: IntervalStyle? {
        get { engine.intervalStyle() }
        set { engine.setIntervalStyle(style: newValue) }
    }
    #endif

    public var dateFormat: DateFormat {
        get { engine.dateFormat() }
        set { engine.setDateFormat(format: newValue) }
    }

    public var weekendDays: WeekendDays {
        get { engine.weekendDays() }
        set { engine.setWeekendDays(weekend: newValue) }
    }

    /// Sets the default timezone by abbreviation, city, IANA name, or UTC offset string
    /// (e.g. `"EST"`, `"Tokyo"`, `"America/New_York"`, `"+05:30"`). Pass `nil` to reset to UTC.
    ///
    /// Cities and IANA names follow daylight saving time; abbreviations and offsets are fixed.
    public func setDefaultTimezone(_ timezone: String?) throws {
        try bridged { try engine.setDefaultTimezone(timezone: timezone) }
    }

    /// Sets the default timezone from a Foundation `TimeZone` (e.g. `.current`). Pass `nil` to reset to UTC.
    ///
    /// Daylight saving time follows the zone's rules for each date.
    public func setDefaultTimezone(_ timeZone: TimeZone?) {
        engine.setDefaultTimezone(foundation: timeZone)
    }

    /// Enables common speed unit display overrides (`"mi/h"` -> `"mph"`, `"km/h"` -> `"kmph"`).
    public func enableCommonSpeedOverrides() {
        engine.enableCommonSpeedOverrides()
    }

    /// Displays unit string `pattern` as `replacement` (e.g. `"mi/h"` -> `"mph"`).
    public func setUnitDisplayOverride(pattern: String, replacement: String) {
        engine.setUnitDisplayOverride(pattern: pattern, replacement: replacement)
    }

    /// Clears all custom unit display overrides.
    public func clearUnitDisplayOverrides() {
        engine.clearUnitDisplayOverrides()
    }
}

// MARK: - AbacusSession (Actor-Isolated Wrapper)

/// Actor-isolated Abacus session for structured Swift concurrency.
///
/// Guarantees serial execution of expressions, variable assignments, and currency updates
/// within an asynchronous context. All methods throw ``AbacusError``.
public actor AbacusSession {
    private let engine: AbacusEngine

    /// Creates a new actor-isolated `AbacusSession`.
    public init() {
        self.engine = AbacusEngine()
    }

    /// Creates a new actor-isolated `AbacusSession` configured with the given Foundation `TimeZone`.
    ///
    /// Daylight saving time follows the zone's rules for each date.
    public init(timeZone: TimeZone) {
        self.engine = AbacusEngine()
        self.engine.setDefaultTimezone(foundation: timeZone)
    }

    // MARK: - Evaluation

    /// Evaluates a mathematical expression or variable assignment string.
    @discardableResult
    public func evaluate(_ expr: String) throws -> CalculationResult {
        try bridged { try engine.evaluate(expr: expr) }
    }

    /// Evaluates an expression and returns its display string.
    @discardableResult
    public func eval(_ expr: String) throws -> String {
        try bridged { try engine.evalDisplay(expr: expr) }
    }

    /// Evaluates an expression and returns its scalar numeric value without string formatting.
    public func scalar(_ expr: String) throws -> Double? {
        try bridged { try engine.evalScalar(expr: expr) }
    }

    /// Lenient "as-you-type" evaluation for live launcher/calculator UIs.
    @discardableResult
    public func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try bridged { try engine.evaluateLenient(expr: expr) }
    }

    /// Lenient "as-you-type" evaluation returning only the formatted display string.
    @discardableResult
    public func evalLenient(_ expr: String) throws -> String {
        try bridged { try engine.evalLenientDisplay(expr: expr) }
    }

    /// Evaluates `expr` as a scalar and formats it broken down across `units`.
    public func evalCompound(_ expr: String, units: [String]) throws -> String {
        try bridged { try engine.evalCompound(expr: expr, units: units) }
    }

    // MARK: - Compiled Expressions

    public func compile(_ expr: String) throws -> CompiledExpression {
        try bridged { try engine.compile(expr: expr) }
    }

    @discardableResult
    public func evaluate(_ compiled: CompiledExpression) throws -> CalculationResult {
        try bridged { try engine.evaluateCompiled(compiled: compiled) }
    }

    @discardableResult
    public func eval(_ compiled: CompiledExpression) throws -> String {
        try bridged { try engine.evalCompiledDisplay(compiled: compiled) }
    }

    public func scalar(_ compiled: CompiledExpression) throws -> Double? {
        try bridged { try engine.evalCompiledScalar(compiled: compiled) }
    }

    #if !ABACUS_LITE
    // MARK: - Editor Helpers

    public func highlight(_ expr: String) -> [HighlightSpan] {
        engine.highlight(expr: expr)
    }

    public func completions(for line: String, cursorByte: UInt32) -> CompletionResult {
        engine.completions(line: line, cursorByte: cursorByte)
    }

    public func completions(for line: String, cursor: String.Index) -> CompletionResult {
        let byteOffset = clampedUInt32(line.utf8.distance(from: line.startIndex, to: cursor))
        return engine.completions(line: line, cursorByte: byteOffset)
    }
    #endif

    // MARK: - Variables & Currencies

    /// Sets a dimensionless scalar variable. See `Abacus.setVariable(_:value:)` for validation rules.
    public func setVariable(_ name: String, value: Double) throws {
        try bridged { try engine.setVariableScalar(name: name, value: value) }
    }

    public func removeVariable(_ name: String) {
        engine.removeVariable(name: name)
    }

    public func clearVariables() {
        engine.clearVariables()
    }

    /// Resets user-defined variables back to standard mathematical constants.
    public func resetVariables() {
        engine.resetVariables()
    }

    /// Updates currency exchange rates from a Frankfurter JSON string.
    public func updateExchangeRates(json: String) throws {
        try bridged { try engine.updateExchangeRates(jsonRates: json) }
    }

    /// Sets the exchange rate for a single currency code in units per 1 USD.
    /// See `Abacus.setCurrencyRate(_:ratePerUSD:)` for validation rules.
    public func setCurrencyRate(_ code: String, ratePerUSD: Double) throws {
        try bridged { try engine.setCurrencyRate(code: code, ratePerUsd: ratePerUSD) }
    }

    /// Asynchronously fetches live exchange rates from Frankfurter API and updates the session.
    public func syncCurrencyRates(
        from url: URL = CurrencySync.defaultEndpoint,
        session: URLSession = .shared
    ) async throws {
        let json = try await CurrencySync.fetchLatestRates(from: url, session: session)
        try updateExchangeRates(json: json)
    }

    // MARK: - Configuration

    public func setAngleMode(_ mode: AngleMode) { engine.setAngleMode(mode: mode) }
    public func angleMode() -> AngleMode { engine.angleMode() }

    public func setNotation(_ notation: Notation) { engine.setNotation(notation: notation) }
    public func notation() -> Notation { engine.notation() }

    public func setUnitStyle(_ style: UnitStyle) { engine.setUnitStyle(style: style) }
    public func unitStyle() -> UnitStyle { engine.unitStyle() }

    public func setThousandsSeparator(_ enabled: Bool) { engine.setThousandsSeparator(enabled: enabled) }
    public func thousandsSeparator() -> Bool { engine.thousandsSeparator() }

    public func setDecimalPlaces(_ places: Int?) {
        engine.setDecimalPlaces(places: places.map(clampedUInt32))
    }
    public func decimalPlaces() -> Int? { engine.decimalPlaces().map(Int.init) }

    #if !ABACUS_LITE
    public func setSignificantFigures(_ sigFigs: Int?) {
        engine.setSignificantFigures(sigFigs: sigFigs.map(clampedUInt32))
    }
    public func significantFigures() -> Int? { engine.significantFigures().map(Int.init) }

    public func setFollowSignificantFigures(_ enabled: Bool) {
        engine.setFollowSignificantFigures(enabled: enabled)
    }
    public func followSignificantFigures() -> Bool { engine.followSignificantFigures() }
    #endif

    public func setStrictDimensions(_ strict: Bool) { engine.setStrictDimensions(strict: strict) }
    public func strictDimensions() -> Bool { engine.strictDimensions() }

    public func setAutoDerivedUnits(_ enabled: Bool) { engine.setAutoDerivedUnits(enabled: enabled) }
    public func autoDerivedUnits() -> Bool { engine.autoDerivedUnits() }

    public func setImplicitMultiplication(_ enabled: Bool) {
        engine.setImplicitMultiplication(enabled: enabled)
    }
    public func implicitMultiplication() -> Bool { engine.implicitMultiplication() }

    public func setSnapCancellation(_ enabled: Bool) { engine.setSnapCancellation(enabled: enabled) }
    public func snapCancellation() -> Bool { engine.snapCancellation() }

    public func setDecimalSeparator(_ separator: DecimalSeparator) {
        engine.setDecimalSeparator(separator: separator)
    }
    public func decimalSeparator() -> DecimalSeparator { engine.decimalSeparator() }

    public func setDurationInput(_ enabled: Bool) { engine.setDurationInput(enabled: enabled) }
    public func durationInput() -> Bool { engine.durationInput() }

    #if !ABACUS_LITE
    public func setIntervalStyle(_ style: IntervalStyle?) { engine.setIntervalStyle(style: style) }
    public func intervalStyle() -> IntervalStyle? { engine.intervalStyle() }
    #endif

    public func setDateFormat(_ format: DateFormat) { engine.setDateFormat(format: format) }
    public func dateFormat() -> DateFormat { engine.dateFormat() }

    public func setWeekendDays(_ weekend: WeekendDays) { engine.setWeekendDays(weekend: weekend) }
    public func weekendDays() -> WeekendDays { engine.weekendDays() }

    public func setDefaultTimezone(_ timezone: String?) throws {
        try bridged { try engine.setDefaultTimezone(timezone: timezone) }
    }

    public func setDefaultTimezone(_ timeZone: TimeZone?) {
        engine.setDefaultTimezone(foundation: timeZone)
    }

    public func enableCommonSpeedOverrides() { engine.enableCommonSpeedOverrides() }
    public func setUnitDisplayOverride(pattern: String, replacement: String) {
        engine.setUnitDisplayOverride(pattern: pattern, replacement: replacement)
    }
    public func clearUnitDisplayOverrides() { engine.clearUnitDisplayOverrides() }
}
