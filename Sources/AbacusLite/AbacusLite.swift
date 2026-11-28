import Foundation
@_exported import AbacusLiteRS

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
extension DateFormat: @unchecked Sendable {}
extension WeekendDays: @unchecked Sendable {}

// MARK: - Abacus (Lightweight Lite Wrapper)

/// Lightweight, thread-safe Swift wrapper for the Abacus `launcher` preset (`AbacusLite`).
///
/// Includes core physical units, currencies, dates/timezones (with city & IANA aliases),
/// number scales, number bases, compound units, lenient as-you-type evaluation, and compiled
/// expressions, while omitting stats, distributions, financial functions, intervals, and editor
/// helpers for a minimal binary footprint.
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

    @discardableResult
    public static func evaluate(_ expr: String) throws -> CalculationResult {
        try evaluateShared(expr: expr)
    }

    @discardableResult
    public static func eval(_ expr: String) throws -> String {
        try evalShared(expr: expr)
    }

    public static func scalar(_ expr: String) throws -> Double? {
        try evalScalarShared(expr: expr)
    }

    @discardableResult
    public static func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try evalLenientShared(expr: expr)
    }

    // MARK: - Evaluation

    @discardableResult
    public func evaluate(_ expr: String) throws -> CalculationResult {
        try engine.evaluate(expr: expr)
    }

    @discardableResult
    public func eval(_ expr: String) throws -> String {
        try engine.evalDisplay(expr: expr)
    }

    public func scalar(_ expr: String) throws -> Double? {
        try engine.evalScalar(expr: expr)
    }

    @discardableResult
    public func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try engine.evaluateLenient(expr: expr)
    }

    @discardableResult
    public func evalLenient(_ expr: String) throws -> String {
        try engine.evalLenientDisplay(expr: expr)
    }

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

    public func resetVariables() {
        engine.resetVariables()
    }

    public func updateExchangeRates(json: String) throws {
        try engine.updateExchangeRates(jsonRates: json)
    }

    public func setCurrencyRate(_ code: String, ratePerUSD: Double) {
        engine.setCurrencyRate(code: code, ratePerUsd: ratePerUSD)
    }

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

    public var dateFormat: DateFormat {
        get { engine.dateFormat() }
        set { engine.setDateFormat(format: newValue) }
    }

    public var weekendDays: WeekendDays {
        get { engine.weekendDays() }
        set { engine.setWeekendDays(weekend: newValue) }
    }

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

    public func enableCommonSpeedOverrides() {
        engine.enableCommonSpeedOverrides()
    }

    public func setUnitDisplayOverride(pattern: String, replacement: String) {
        engine.setUnitDisplayOverride(pattern: pattern, replacement: replacement)
    }

    public func clearUnitDisplayOverrides() {
        engine.clearUnitDisplayOverrides()
    }
}

// MARK: - AbacusSession (Actor-Isolated Wrapper)

public actor AbacusSession {
    private let engine: AbacusEngine

    public init() {
        self.engine = AbacusEngine()
    }

    public init(timeZone: TimeZone) {
        self.engine = AbacusEngine()
        let name = timeZone.abbreviation() ?? timeZone.identifier
        let offsetMinutes = Int32(timeZone.secondsFromGMT() / 60)
        self.engine.setDefaultTimezoneOffset(name: name, offsetMinutes: offsetMinutes)
    }

    @discardableResult
    public func evaluate(_ expr: String) throws -> CalculationResult {
        try engine.evaluate(expr: expr)
    }

    @discardableResult
    public func eval(_ expr: String) throws -> String {
        try engine.evalDisplay(expr: expr)
    }

    public func scalar(_ expr: String) throws -> Double? {
        try engine.evalScalar(expr: expr)
    }

    @discardableResult
    public func evaluateLenient(_ expr: String) throws -> CalculationResult {
        try engine.evaluateLenient(expr: expr)
    }

    @discardableResult
    public func evalLenient(_ expr: String) throws -> String {
        try engine.evalLenientDisplay(expr: expr)
    }

    public func evalCompound(_ expr: String, units: [String]) throws -> String {
        try engine.evalCompound(expr: expr, units: units)
    }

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

    public func setVariable(_ name: String, value: Double) {
        engine.setVariableScalar(name: name, value: value)
    }

    public func removeVariable(_ name: String) {
        engine.removeVariable(name: name)
    }

    public func clearVariables() {
        engine.clearVariables()
    }

    public func resetVariables() {
        engine.resetVariables()
    }

    public func updateExchangeRates(json: String) throws {
        try engine.updateExchangeRates(jsonRates: json)
    }

    public func setCurrencyRate(_ code: String, ratePerUSD: Double) {
        engine.setCurrencyRate(code: code, ratePerUsd: ratePerUSD)
    }

    public func syncCurrencyRates(
        from url: URL = CurrencySync.defaultEndpoint,
        session: URLSession = .shared
    ) async throws {
        let json = try await CurrencySync.fetchLatestRates(from: url, session: session)
        try updateExchangeRates(json: json)
    }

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
