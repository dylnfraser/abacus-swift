import Foundation
@_exported import AbacusRS

// MARK: - Swift Concurrency Conformances

extension CalculationResult: @unchecked Sendable, CustomStringConvertible {
    public var description: String {
        display
    }
}

extension ResultKind: @unchecked Sendable {}
extension CompiledExpression: @unchecked Sendable {}
extension AngleMode: @unchecked Sendable {}
extension Notation: @unchecked Sendable {}
extension UnitStyle: @unchecked Sendable {}
extension IntervalStyle: @unchecked Sendable {}
extension DateFormat: @unchecked Sendable {}
extension WeekendDays: @unchecked Sendable {}
extension HighlightKind: @unchecked Sendable {}
extension HighlightSpan: @unchecked Sendable {}
extension CompletionKind: @unchecked Sendable {}
extension CompletionItem: @unchecked Sendable {}
extension CompletionResult: @unchecked Sendable {}

// MARK: - Abacus (Thread-Safe Wrapper)

/// High-level, thread-safe Swift wrapper for the Abacus mathematical evaluation engine.
///
/// Wraps the underlying Rust `AbacusEngine` (backed by a read-write lock so concurrent
/// read-only evaluations, highlighting, and completions run in parallel) and provides
/// an idiomatic Swift interface supporting arithmetic, dimensional analysis, interval
/// calculations, dates/timezones, compiled bytecode evaluation, and currency conversions.
public final class Abacus: @unchecked Sendable {
    private let engine: AbacusEngine

    /// Creates a new `Abacus` instance pre-configured with standard physical units,
    /// mathematical constants (`pi`, `e`, `tau`, `phi`), and currency conversions.
    ///
    /// Dates and `now`/`today` default to UTC unless configured via ``setDefaultTimezone(_:)-4t2q``
    /// or ``init(timeZone:)``.
    public init() {
        self.engine = AbacusEngine()
    }

    /// Creates a new `Abacus` instance configured with the given Foundation `TimeZone`
    /// as its default timezone for `now`, `today`, and bare dates/times.
    public convenience init(timeZone: TimeZone) {
        self.init()
        setDefaultTimezone(timeZone)
    }

    // MARK: - Lock-Free One-Shot Evaluation

    /// Evaluates an expression using the process-wide shared standard engine without
    /// allocating an engine instance or acquiring any lock.
    @discardableResult
    public static func evaluate(_ expr: String) throws -> CalculationResult {
        try evaluateShared(expr: expr)
    }

    /// Evaluates an expression to its display string using the process-wide shared standard engine.
    @discardableResult
    public static func eval(_ expr: String) throws -> String {
        try evalShared(expr: expr)
    }

    /// Evaluates an expression to its raw scalar number using the process-wide shared standard
    /// engine, skipping string formatting.
    public static func scalar(_ expr: String) throws -> Double? {
        try evalScalarShared(expr: expr)
    }

    /// Leniently evaluates an expression as-you-type using the process-wide shared standard engine.
    @discardableResult
    public static func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try evalLenientShared(expr: expr)
    }

    // MARK: - Evaluation

    /// Evaluates a mathematical expression or variable assignment string.
    ///
    /// - Parameter expr: The expression to evaluate (e.g. `"10 N * 5 m"`, `"[1 m, 2 m] + 50 cm"`, `"x = 10"`).
    /// - Returns: A `CalculationResult` containing display string, kind, raw scalar number, and unit.
    /// - Throws: `AbacusFfiError` if evaluation or parsing fails.
    @discardableResult
    public func evaluate(_ expr: String) throws -> CalculationResult {
        try engine.evaluate(expr: expr)
    }

    /// Evaluates a mathematical expression and returns the human-readable display string.
    ///
    /// Uses a fast path that skips separate unit marshaling across FFI.
    ///
    /// - Parameter expr: The expression to evaluate.
    /// - Returns: Formatted result string (e.g. `"50 J"`).
    @discardableResult
    public func eval(_ expr: String) throws -> String {
        try engine.evalDisplay(expr: expr)
    }

    /// Evaluates a mathematical expression expected to produce a scalar number.
    ///
    /// Uses a fast path that skips display string formatting entirely.
    ///
    /// - Parameter expr: The expression to evaluate.
    /// - Returns: The raw numeric scalar value if present, or `nil`.
    public func scalar(_ expr: String) throws -> Double? {
        try engine.evalScalar(expr: expr)
    }

    /// Lenient "as-you-type" evaluation for live launcher/calculator UIs: strips conversational
    /// filler (`"what is 15% of $84?"`), removes thousands commas, auto-closes unmatched
    /// parentheses/brackets, and trims incomplete trailing operators (`"50 + 20 +"` -> `70`).
    @discardableResult
    public func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try engine.evaluateLenient(expr: expr)
    }

    /// Lenient "as-you-type" evaluation returning only the formatted display string.
    @discardableResult
    public func evalLenient(_ expr: String) throws -> String {
        try engine.evalLenientDisplay(expr: expr)
    }

    /// Evaluates `expr` as a scalar and formats it broken down across `units`
    /// (e.g., `evalCompound("5000 s", units: ["h", "min", "s"])` -> `"1 h 23 min 20 s"`).
    public func evalCompound(_ expr: String, units: [String]) throws -> String {
        try engine.evalCompound(expr: expr, units: units)
    }

    // MARK: - Compiled Expressions (Bytecode VM)

    /// Compiles an expression once for fast repeated evaluation via the bytecode VM.
    public func compile(_ expr: String) throws -> CompiledExpression {
        try engine.compile(expr: expr)
    }

    /// Evaluates a previously compiled expression against the engine's current variables and settings.
    @discardableResult
    public func evaluate(_ compiled: CompiledExpression) throws -> CalculationResult {
        try engine.evaluateCompiled(compiled: compiled)
    }

    /// Evaluates a previously compiled expression and returns its formatted display string.
    @discardableResult
    public func eval(_ compiled: CompiledExpression) throws -> String {
        try engine.evalCompiledDisplay(compiled: compiled)
    }

    /// Evaluates a previously compiled expression and returns its raw scalar value without string formatting.
    public func scalar(_ compiled: CompiledExpression) throws -> Double? {
        try engine.evalCompiledScalar(compiled: compiled)
    }

    // MARK: - Editor Helpers (Highlighting & Completions)

    /// Returns sorted, non-overlapping UTF-8 byte spans for theme-agnostic syntax highlighting.
    public func highlight(_ expr: String) -> [HighlightSpan] {
        engine.highlight(expr: expr)
    }

    /// Returns dimension-aware tab-completion candidates at the given UTF-8 byte offset.
    public func completions(for line: String, cursorByte: UInt32) -> CompletionResult {
        engine.completions(line: line, cursorByte: cursorByte)
    }

    /// Returns dimension-aware tab-completion candidates at the given `String.Index`.
    public func completions(for line: String, cursor: String.Index) -> CompletionResult {
        let byteOffset = UInt32(line.utf8.distance(from: line.startIndex, to: cursor))
        return engine.completions(line: line, cursorByte: byteOffset)
    }

    // MARK: - Variables & Currencies

    /// Sets a dimensionless scalar variable directly without parsing, keeping compiled expressions valid.
    public func setVariable(_ name: String, value: Double) {
        engine.setVariableScalar(name: name, value: value)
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
    public func updateExchangeRates(json: String) throws {
        try engine.updateExchangeRates(jsonRates: json)
    }

    /// Sets the exchange rate for a single currency code in units per 1 USD (e.g. `"EUR"`, `0.86`).
    public func setCurrencyRate(_ code: String, ratePerUSD: Double) {
        engine.setCurrencyRate(code: code, ratePerUsd: ratePerUSD)
    }

    /// Asynchronously fetches live exchange rates from the Frankfurter API and updates the engine.
    ///
    /// - Parameters:
    ///   - url: Custom API endpoint URL (defaults to `https://api.frankfurter.dev/v1/latest?base=USD`).
    ///   - session: `URLSession` instance to use for network requests.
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
        set { engine.setDecimalPlaces(places: newValue.map { UInt32(max(0, $0)) }) }
    }

    public var significantFigures: Int? {
        get { engine.significantFigures().map(Int.init) }
        set { engine.setSignificantFigures(sigFigs: newValue.map { UInt32(max(0, $0)) }) }
    }

    public var followSignificantFigures: Bool {
        get { engine.followSignificantFigures() }
        set { engine.setFollowSignificantFigures(enabled: newValue) }
    }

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

    public var intervalStyle: IntervalStyle? {
        get { engine.intervalStyle() }
        set { engine.setIntervalStyle(style: newValue) }
    }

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
    public func setDefaultTimezone(_ timezone: String?) throws {
        try engine.setDefaultTimezone(timezone: timezone)
    }

    /// Sets the default timezone from a Foundation `TimeZone` (e.g. `.current`). Pass `nil` to reset to UTC.
    public func setDefaultTimezone(_ timeZone: TimeZone?) {
        guard let timeZone else {
            try? engine.setDefaultTimezone(timezone: nil)
            return
        }
        let name = timeZone.abbreviation() ?? timeZone.identifier
        let offsetMinutes = Int32(timeZone.secondsFromGMT() / 60)
        engine.setDefaultTimezoneOffset(name: name, offsetMinutes: offsetMinutes)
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
/// within an asynchronous context.
public actor AbacusSession {
    private let engine: AbacusEngine

    /// Creates a new actor-isolated `AbacusSession`.
    public init() {
        self.engine = AbacusEngine()
    }

    /// Creates a new actor-isolated `AbacusSession` configured with the given Foundation `TimeZone`.
    public init(timeZone: TimeZone) {
        self.engine = AbacusEngine()
        let name = timeZone.abbreviation() ?? timeZone.identifier
        let offsetMinutes = Int32(timeZone.secondsFromGMT() / 60)
        self.engine.setDefaultTimezoneOffset(name: name, offsetMinutes: offsetMinutes)
    }

    // MARK: - Evaluation

    /// Evaluates a mathematical expression or variable assignment string.
    @discardableResult
    public func evaluate(_ expr: String) throws -> CalculationResult {
        try engine.evaluate(expr: expr)
    }

    /// Evaluates an expression and returns its display string.
    @discardableResult
    public func eval(_ expr: String) throws -> String {
        try engine.evalDisplay(expr: expr)
    }

    /// Evaluates an expression and returns its scalar numeric value without string formatting.
    public func scalar(_ expr: String) throws -> Double? {
        try engine.evalScalar(expr: expr)
    }

    /// Lenient "as-you-type" evaluation for live launcher/calculator UIs.
    @discardableResult
    public func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try engine.evaluateLenient(expr: expr)
    }

    /// Lenient "as-you-type" evaluation returning only the formatted display string.
    @discardableResult
    public func evalLenient(_ expr: String) throws -> String {
        try engine.evalLenientDisplay(expr: expr)
    }

    /// Evaluates `expr` as a scalar and formats it broken down across `units`.
    public func evalCompound(_ expr: String, units: [String]) throws -> String {
        try engine.evalCompound(expr: expr, units: units)
    }

    // MARK: - Compiled Expressions

    public func compile(_ expr: String) throws -> CompiledExpression {
        try engine.compile(expr: expr)
    }

    @discardableResult
    public func evaluate(_ compiled: CompiledExpression) throws -> CalculationResult {
        try engine.evaluateCompiled(compiled: compiled)
    }

    @discardableResult
    public func eval(_ compiled: CompiledExpression) throws -> String {
        try engine.evalCompiledDisplay(compiled: compiled)
    }

    public func scalar(_ compiled: CompiledExpression) throws -> Double? {
        try engine.evalCompiledScalar(compiled: compiled)
    }

    // MARK: - Editor Helpers

    public func highlight(_ expr: String) -> [HighlightSpan] {
        engine.highlight(expr: expr)
    }

    public func completions(for line: String, cursorByte: UInt32) -> CompletionResult {
        engine.completions(line: line, cursorByte: cursorByte)
    }

    public func completions(for line: String, cursor: String.Index) -> CompletionResult {
        let byteOffset = UInt32(line.utf8.distance(from: line.startIndex, to: cursor))
        return engine.completions(line: line, cursorByte: byteOffset)
    }

    // MARK: - Variables & Currencies

    public func setVariable(_ name: String, value: Double) {
        engine.setVariableScalar(name: name, value: value)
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
        try engine.updateExchangeRates(jsonRates: json)
    }

    /// Sets the exchange rate for a single currency code in units per 1 USD.
    public func setCurrencyRate(_ code: String, ratePerUSD: Double) {
        engine.setCurrencyRate(code: code, ratePerUsd: ratePerUSD)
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
        engine.setDecimalPlaces(places: places.map { UInt32(max(0, $0)) })
    }
    public func decimalPlaces() -> Int? { engine.decimalPlaces().map(Int.init) }

    public func setSignificantFigures(_ sigFigs: Int?) {
        engine.setSignificantFigures(sigFigs: sigFigs.map { UInt32(max(0, $0)) })
    }
    public func significantFigures() -> Int? { engine.significantFigures().map(Int.init) }

    public func setFollowSignificantFigures(_ enabled: Bool) {
        engine.setFollowSignificantFigures(enabled: enabled)
    }
    public func followSignificantFigures() -> Bool { engine.followSignificantFigures() }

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

    public func setIntervalStyle(_ style: IntervalStyle?) { engine.setIntervalStyle(style: style) }
    public func intervalStyle() -> IntervalStyle? { engine.intervalStyle() }

    public func setDateFormat(_ format: DateFormat) { engine.setDateFormat(format: format) }
    public func dateFormat() -> DateFormat { engine.dateFormat() }

    public func setWeekendDays(_ weekend: WeekendDays) { engine.setWeekendDays(weekend: weekend) }
    public func weekendDays() -> WeekendDays { engine.weekendDays() }

    public func setDefaultTimezone(_ timezone: String?) throws {
        try engine.setDefaultTimezone(timezone: timezone)
    }

    public func setDefaultTimezone(_ timeZone: TimeZone?) {
        guard let timeZone else {
            try? engine.setDefaultTimezone(timezone: nil)
            return
        }
        let name = timeZone.abbreviation() ?? timeZone.identifier
        let offsetMinutes = Int32(timeZone.secondsFromGMT() / 60)
        engine.setDefaultTimezoneOffset(name: name, offsetMinutes: offsetMinutes)
    }

    public func enableCommonSpeedOverrides() { engine.enableCommonSpeedOverrides() }
    public func setUnitDisplayOverride(pattern: String, replacement: String) {
        engine.setUnitDisplayOverride(pattern: pattern, replacement: replacement)
    }
    public func clearUnitDisplayOverrides() { engine.clearUnitDisplayOverrides() }
}
