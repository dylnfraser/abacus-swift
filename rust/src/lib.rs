use std::sync::{Arc, RwLock};

uniffi::setup_scaffolding!();

/// Machine-readable category of an [`AbacusFfiError`].
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum AbacusErrorCode {
    UnknownUnit,
    UnknownFunction,
    UnexpectedCharacter,
    IncompatibleDimensions,
    IncompatibleFunctionArguments,
    AffineUnitOperation,
    UnexpectedToken,
    UnexpectedEnd,
    UnclosedParen,
    UnclosedBracket,
    IntervalInFunction,
    InvalidDate,
    InvalidNumber,
    IncompatibleOperatorType,
    IncompatibleWithConversion,
    RecursionLimitExceeded,
    ExponentLimitExceeded,
    UndefinedVariable,
    CurrencyRateError,
    /// The expression is an assignment but the engine it was sent to is read-only
    /// (the process-wide shared engine).
    AssignmentNotSupported,
    /// A setter was given an invalid name, code, or value.
    InvalidArgument,
    /// No longer thrown: the engine recovers its lock after a panic. Kept for source compatibility.
    LockFailure,
    /// Any other evaluation error.
    EvaluationError,
    /// The engine hit an internal bug (a Rust panic). The engine is still usable.
    InternalError,
}

/// A UTF-8 byte range within the evaluated expression.
#[derive(uniffi::Record, Debug, Clone, Copy, PartialEq, Eq)]
pub struct ErrorSpan {
    pub start: u32,
    pub end: u32,
}

/// Error emitted during Abacus evaluation or state manipulation.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum AbacusFfiError {
    #[error("{message}")]
    Failure {
        code: AbacusErrorCode,
        /// The offending token, unit, function, or value, when the error names one.
        detail: Option<String>,
        /// Human-readable description.
        message: String,
        /// Byte range of the expression the error refers to, when known.
        span: Option<ErrorSpan>,
        /// Extra context, such as the units on both sides of a failed operation.
        note: Option<String>,
    },
}

impl AbacusFfiError {
    fn new(code: AbacusErrorCode, detail: Option<String>, message: String) -> Self {
        Self::Failure {
            code,
            detail,
            message,
            span: None,
            note: None,
        }
    }

    fn invalid_argument(message: impl Into<String>) -> Self {
        let message = message.into();
        Self::new(
            AbacusErrorCode::InvalidArgument,
            None,
            format!("Invalid argument: {message}"),
        )
    }

    fn assignment_not_supported() -> Self {
        Self::new(
            AbacusErrorCode::AssignmentNotSupported,
            None,
            "The shared engine is read-only; create an Abacus instance to assign variables"
                .to_string(),
        )
    }
}

impl From<abacus::AbacusError> for AbacusFfiError {
    fn from(err: abacus::AbacusError) -> Self {
        use abacus::AbacusError as E;
        use AbacusErrorCode as C;
        let message = err.to_string();
        let (code, detail) = match err {
            E::UnknownUnit(u) => (C::UnknownUnit, Some(u)),
            E::UnknownFunction(f) => (C::UnknownFunction, Some(f)),
            E::UnexpectedCharacter(c) => (C::UnexpectedCharacter, Some(c.to_string())),
            E::IncompatibleDimensions => (C::IncompatibleDimensions, None),
            E::IncompatibleFunctionArguments => (C::IncompatibleFunctionArguments, None),
            E::AffineUnitOperation(op) => (C::AffineUnitOperation, Some(op.to_string())),
            E::UnexpectedToken(t) => (C::UnexpectedToken, Some(t)),
            E::UnexpectedEnd => (C::UnexpectedEnd, None),
            E::UnclosedParen => (C::UnclosedParen, None),
            E::UnclosedBracket => (C::UnclosedBracket, None),
            E::IntervalInFunction => (C::IntervalInFunction, None),
            E::InvalidDate(d) => (C::InvalidDate, Some(d)),
            E::InvalidNumber(n) => (C::InvalidNumber, Some(n)),
            E::IncompatibleOperatorType(o) => (C::IncompatibleOperatorType, Some(o)),
            E::IncompatibleWithConversion(c) => (C::IncompatibleWithConversion, Some(c)),
            E::RecursionLimitExceeded => (C::RecursionLimitExceeded, None),
            E::ExponentLimitExceeded => (C::ExponentLimitExceeded, None),
            E::UndefinedVariable(v) => (C::UndefinedVariable, Some(v)),
            E::EvaluationError(e) => (C::EvaluationError, Some(e)),
            E::CurrencyRateError(c) => (C::CurrencyRateError, Some(c)),
            #[allow(unreachable_patterns)]
            _ => (C::EvaluationError, None),
        };
        Self::new(code, detail, message)
    }
}

impl From<abacus::Diagnostic> for AbacusFfiError {
    fn from(diag: abacus::Diagnostic) -> Self {
        Self::from_diagnostic(diag, None)
    }
}

impl AbacusFfiError {
    /// Converts a diagnostic, keeping its span only when it refers to `original` (lenient
    /// evaluation rewrites the input, so its spans may not line up with what the caller passed).
    fn from_diagnostic(diag: abacus::Diagnostic, original: Option<&str>) -> Self {
        let keep_span = original.is_none_or(|o| o == diag.source());
        let span = if keep_span {
            diag.span().map(|s| ErrorSpan {
                start: u32::try_from(s.start).unwrap_or(u32::MAX),
                end: u32::try_from(s.end).unwrap_or(u32::MAX),
            })
        } else {
            None
        };
        let note = diag.note().map(str::to_string);
        let mut out = Self::from(diag.into_error());
        let Self::Failure {
            span: ref mut s,
            note: ref mut n,
            ..
        } = out;
        *s = span;
        *n = note;
        out
    }
}

/// The category of evaluation result.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum ResultKind {
    Scalar,
    Interval,
    Date,
    Hash,
}

/// How decimals are written in input expressions. Results are always displayed with a `.`.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum DecimalSeparator {
    /// `1.5`, with `,` separating function arguments (`max(1.5, 2)`). The default.
    Period,
    /// `1,5`, with `.` grouping thousands (`1.234,5`). A `,` between two digits is a decimal
    /// comma, so arguments are separated with `;` (`max(1,5; 2,5)`) or `, ` with a space.
    Comma,
}

impl From<DecimalSeparator> for abacus::DecimalSeparator {
    fn from(d: DecimalSeparator) -> Self {
        match d {
            DecimalSeparator::Period => Self::Period,
            DecimalSeparator::Comma => Self::Comma,
        }
    }
}

impl From<abacus::DecimalSeparator> for DecimalSeparator {
    fn from(d: abacus::DecimalSeparator) -> Self {
        match d {
            abacus::DecimalSeparator::Comma => Self::Comma,
            // `abacus::DecimalSeparator` is non-exhaustive; anything else reads as the default.
            _ => Self::Period,
        }
    }
}

/// Angle unit assumed for bare numbers passed to trig functions and returned by inverse trig.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum AngleMode {
    Radians,
    Degrees,
    Gradians,
}

impl From<AngleMode> for abacus::AngleMode {
    fn from(m: AngleMode) -> Self {
        match m {
            AngleMode::Radians => Self::Radians,
            AngleMode::Degrees => Self::Degrees,
            AngleMode::Gradians => Self::Gradians,
        }
    }
}

impl From<abacus::AngleMode> for AngleMode {
    fn from(m: abacus::AngleMode) -> Self {
        match m {
            abacus::AngleMode::Radians => Self::Radians,
            abacus::AngleMode::Degrees => Self::Degrees,
            abacus::AngleMode::Gradians => Self::Gradians,
        }
    }
}

/// Number formatting notation.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum Notation {
    Standard,
    Scientific,
    Engineering,
}

impl From<Notation> for abacus::Notation {
    fn from(n: Notation) -> Self {
        match n {
            Notation::Standard => Self::Standard,
            Notation::Scientific => Self::Scientific,
            Notation::Engineering => Self::Engineering,
        }
    }
}

impl From<abacus::Notation> for Notation {
    fn from(n: abacus::Notation) -> Self {
        match n {
            abacus::Notation::Standard => Self::Standard,
            abacus::Notation::Scientific => Self::Scientific,
            abacus::Notation::Engineering => Self::Engineering,
        }
    }
}

/// Unit formatting style for composite and reciprocal units.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum UnitStyle {
    /// Fractions when dividing (`m/s`), negative powers for pure reciprocals (`cm^-1`).
    Mixed,
    /// Always as a fraction (`m/s`, `1/cm`).
    Fractional,
    /// Always as powers (`m*s^-1`, `cm^-1`).
    Exponential,
}

impl From<UnitStyle> for abacus::UnitStyle {
    fn from(s: UnitStyle) -> Self {
        match s {
            UnitStyle::Mixed => Self::Mixed,
            UnitStyle::Fractional => Self::Fractional,
            UnitStyle::Exponential => Self::Exponential,
        }
    }
}

impl From<abacus::UnitStyle> for UnitStyle {
    fn from(s: abacus::UnitStyle) -> Self {
        match s {
            abacus::UnitStyle::Mixed => Self::Mixed,
            abacus::UnitStyle::Fractional => Self::Fractional,
            abacus::UnitStyle::Exponential => Self::Exponential,
        }
    }
}

/// Interval formatting style (`[a, b]` vs `a..b`).
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum IntervalStyle {
    Bracket,
    Range,
}

impl From<IntervalStyle> for abacus::IntervalStyle {
    fn from(s: IntervalStyle) -> Self {
        match s {
            IntervalStyle::Bracket => Self::Bracket,
            IntervalStyle::Range => Self::Range,
        }
    }
}

impl From<abacus::IntervalStyle> for IntervalStyle {
    fn from(s: abacus::IntervalStyle) -> Self {
        match s {
            abacus::IntervalStyle::Bracket => Self::Bracket,
            abacus::IntervalStyle::Range => Self::Range,
        }
    }
}

/// Date output (and ambiguous `NN-NN-YYYY` input) format.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum DateFormat {
    /// "August 7, 2026"
    MonthDayYear,
    /// DD-MM-YYYY
    Ddmmyyyy,
    /// YYYY-MM-DD (ISO)
    Yyyymmdd,
    /// MM-DD-YYYY (US)
    Mmddyyyy,
}

impl From<DateFormat> for abacus::DateFormat {
    fn from(f: DateFormat) -> Self {
        match f {
            DateFormat::MonthDayYear => Self::MonthDayYear,
            DateFormat::Ddmmyyyy => Self::DDMMYYYY,
            DateFormat::Yyyymmdd => Self::YYYYMMDD,
            DateFormat::Mmddyyyy => Self::MMDDYYYY,
        }
    }
}

impl From<abacus::DateFormat> for DateFormat {
    fn from(f: abacus::DateFormat) -> Self {
        match f {
            abacus::DateFormat::MonthDayYear => Self::MonthDayYear,
            abacus::DateFormat::DDMMYYYY => Self::Ddmmyyyy,
            abacus::DateFormat::YYYYMMDD => Self::Yyyymmdd,
            abacus::DateFormat::MMDDYYYY => Self::Mmddyyyy,
        }
    }
}

/// Which days count as the weekend in business-day calculations.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum WeekendDays {
    SaturdaySunday,
    FridaySaturday,
    ThursdayFriday,
    SundayOnly,
}

impl From<WeekendDays> for abacus::WeekendDays {
    fn from(w: WeekendDays) -> Self {
        match w {
            WeekendDays::SaturdaySunday => Self::SaturdaySunday,
            WeekendDays::FridaySaturday => Self::FridaySaturday,
            WeekendDays::ThursdayFriday => Self::ThursdayFriday,
            WeekendDays::SundayOnly => Self::SundayOnly,
        }
    }
}

impl From<abacus::WeekendDays> for WeekendDays {
    fn from(w: abacus::WeekendDays) -> Self {
        match w {
            abacus::WeekendDays::SaturdaySunday => Self::SaturdaySunday,
            abacus::WeekendDays::FridaySaturday => Self::FridaySaturday,
            abacus::WeekendDays::ThursdayFriday => Self::ThursdayFriday,
            abacus::WeekendDays::SundayOnly => Self::SundayOnly,
        }
    }
}

/// Semantic category of a syntax-highlighted byte range.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum HighlightKind {
    Number,
    Unit,
    Variable,
    Function,
    Keyword,
    Operator,
    Date,
    Error,
}

impl From<abacus::editor::HighlightKind> for HighlightKind {
    fn from(k: abacus::editor::HighlightKind) -> Self {
        match k {
            abacus::editor::HighlightKind::Number => Self::Number,
            abacus::editor::HighlightKind::Unit => Self::Unit,
            abacus::editor::HighlightKind::Variable => Self::Variable,
            abacus::editor::HighlightKind::Function => Self::Function,
            abacus::editor::HighlightKind::Keyword => Self::Keyword,
            abacus::editor::HighlightKind::Operator => Self::Operator,
            abacus::editor::HighlightKind::Date => Self::Date,
            abacus::editor::HighlightKind::Error => Self::Error,
        }
    }
}

/// A highlighted UTF-8 byte range within an expression.
#[derive(uniffi::Record, Debug, Clone, Copy, PartialEq, Eq)]
pub struct HighlightSpan {
    pub start: u32,
    pub end: u32,
    pub kind: HighlightKind,
}

/// Category of an autocomplete candidate.
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum CompletionKind {
    Variable,
    Function,
    Operator,
    Unit,
}

impl From<abacus::editor::CompletionKind> for CompletionKind {
    fn from(k: abacus::editor::CompletionKind) -> Self {
        match k {
            abacus::editor::CompletionKind::Variable => Self::Variable,
            abacus::editor::CompletionKind::Function => Self::Function,
            abacus::editor::CompletionKind::Operator => Self::Operator,
            abacus::editor::CompletionKind::Unit => Self::Unit,
        }
    }
}

/// A single tab-completion candidate.
#[derive(uniffi::Record, Debug, Clone, PartialEq, Eq)]
pub struct CompletionItem {
    pub name: String,
    pub kind: CompletionKind,
    pub detail: String,
}

/// Autocomplete results and the UTF-8 byte offset where replacement begins.
#[derive(uniffi::Record, Debug, Clone, PartialEq, Eq)]
pub struct CompletionResult {
    pub start_byte: u32,
    pub items: Vec<CompletionItem>,
}

/// Rich calculation result containing human display string, type kind,
/// raw scalar number (if applicable), and unit symbol (if applicable).
#[derive(uniffi::Record, Debug, Clone, PartialEq)]
pub struct CalculationResult {
    pub display: String,
    pub kind: ResultKind,
    /// Numeric value of a scalar result, in `unit`.
    pub scalar_value: Option<f64>,
    pub unit: Option<String>,
    /// Lower bound of an interval result, in `unit`.
    pub low_value: Option<f64>,
    /// Upper bound of an interval result, in `unit`.
    pub high_value: Option<f64>,
    /// Seconds since 1970-01-01T00:00:00Z of a date result. Dates without a timezone are
    /// read as UTC wall-clock time.
    pub date_timestamp: Option<f64>,
    /// Offset from UTC, in seconds, of a date result's timezone at that instant (daylight saving
    /// included). `None` for dates without a timezone and for other kinds.
    pub date_utc_offset_seconds: Option<i32>,
    /// The timezone label in effect at a date result's instant (`"EDT"`, `"CET"`, `"+05:30"`).
    pub date_time_zone_name: Option<String>,
    /// Whether a date result carries a time of day (`tomorrow at 9am`, `now`) rather than being
    /// a whole day (`tomorrow`). `None` for other kinds.
    pub date_has_time: Option<bool>,
}

/// A pre-compiled expression for fast repeated evaluation.
#[derive(uniffi::Object)]
pub struct CompiledExpression {
    inner: abacus::Expr,
}

#[uniffi::export]
impl CompiledExpression {
    /// Returns the original source text of the compiled expression.
    pub fn source(&self) -> String {
        self.inner.source().to_string()
    }
}

/// Whether `expr` is a variable assignment (`x = 5`, not `x == 5`), using the engine's own rule.
#[inline]
fn is_assignment(expr: &str) -> bool {
    abacus::is_assignment(expr)
}

#[inline]
fn render_unit_styled(unit_expr: &abacus::UnitExpr, style: abacus::UnitStyle) -> Option<String> {
    if unit_expr.numerator.is_empty() && unit_expr.denominator.is_empty() {
        return None;
    }
    if unit_expr.denominator.is_empty() {
        if let [sym] = unit_expr.numerator.as_slice() {
            let s = sym.as_str();
            return if s.is_empty() {
                None
            } else {
                Some(s.to_string())
            };
        }
    }
    let mut s = String::with_capacity(16);
    let _ = unit_expr.write_styled(&mut s, style);
    if s.is_empty() {
        None
    } else {
        Some(s)
    }
}

#[inline]
fn build_calculation_result(
    engine: &abacus::Abacus,
    eval_res: &abacus::EvalResult,
) -> CalculationResult {
    let display = engine.format_result(eval_res);
    let style = engine.unit_style();
    let mut result = CalculationResult {
        display,
        kind: ResultKind::Scalar,
        scalar_value: None,
        unit: None,
        low_value: None,
        high_value: None,
        date_timestamp: None,
        date_utc_offset_seconds: None,
        date_time_zone_name: None,
        date_has_time: None,
    };
    match eval_res {
        abacus::EvalResult::Scalar(val) => {
            result.scalar_value = Some(val.amount());
            result.unit = render_unit_styled(&val.unit.display, style);
        }
        abacus::EvalResult::Interval(interval) => {
            result.kind = ResultKind::Interval;
            result.low_value = Some(interval.lo().amount());
            result.high_value = Some(interval.hi().amount());
            result.unit = render_unit_styled(&interval.lo().unit.display, style);
        }
        abacus::EvalResult::Date(date) => {
            result.kind = ResultKind::Date;
            let instant_ms = date.to_epoch_milliseconds();
            result.date_timestamp = Some(instant_ms as f64 / 1000.0);
            if let Some(tz) = &date.timezone {
                result.date_utc_offset_seconds = Some(tz.offset_at_utc(instant_ms) * 60);
                result.date_time_zone_name = Some(tz.name_at_utc(instant_ms).to_string());
            }
            result.date_has_time = Some(date.has_time());
        }
        abacus::EvalResult::Hash(_) => result.kind = ResultKind::Hash,
    }
    result
}

/// Runs `f`, returning `fallback` if it panics. For non-throwing exports: UniFFI turns a panic in
/// one into a crash, because the generated Swift calls it with `try!`.
fn or_on_panic<T>(fallback: T, f: impl FnOnce() -> T) -> T {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(f)).unwrap_or(fallback)
}

#[inline]
fn extract_scalar(eval_res: &abacus::EvalResult) -> Option<f64> {
    match eval_res {
        abacus::EvalResult::Scalar(val) => Some(val.amount()),
        _ => None,
    }
}

/// Converts an error from a fast (span-less) evaluation path. Errors are rare, so this re-runs
/// the detailed evaluator only on failure to recover the error's location in `expr`.
#[cold]
fn located_error(engine: &abacus::Abacus, expr: &str, err: abacus::AbacusError) -> AbacusFfiError {
    match engine.eval_detailed(expr) {
        Err(diag) if diag.error() == &err => AbacusFfiError::from_diagnostic(diag, Some(expr)),
        _ => err.into(),
    }
}

/// Words with fixed meaning in expressions that must not become variable names.
const RESERVED_WORDS: &[&str] = &[
    "in",
    "to",
    "as",
    "of",
    "per",
    "from",
    "and",
    "or",
    "mod",
    "now",
    "today",
    "yesterday",
    "tomorrow",
];

fn validate_variable_name(engine: &abacus::Abacus, name: &str) -> Result<(), AbacusFfiError> {
    let is_ident = name.starts_with(|c: char| c.is_alphabetic() || c == '_')
        && name.chars().all(|c| c.is_alphanumeric() || c == '_');
    if !is_ident {
        return Err(AbacusFfiError::invalid_argument(format!(
            "'{name}' is not a valid variable name (use letters, digits and '_', not starting with a digit)"
        )));
    }
    if RESERVED_WORDS.contains(&name) {
        return Err(AbacusFfiError::invalid_argument(format!(
            "'{name}' is a reserved word"
        )));
    }
    if engine.tokens().function(name).is_some() {
        return Err(AbacusFfiError::invalid_argument(format!(
            "'{name}' is a function name"
        )));
    }
    if engine.units().unit(name).is_ok() {
        return Err(AbacusFfiError::invalid_argument(format!(
            "'{name}' is a unit name"
        )));
    }
    Ok(())
}

/// Validates a rate in units per US dollar: finite, positive, and with a finite reciprocal
/// (the engine stores `1 / rate`, so subnormal rates would become infinity).
fn validate_rate(code: &str, rate_per_usd: f64) -> Result<(), AbacusFfiError> {
    if !rate_per_usd.is_normal() || rate_per_usd <= 0.0 || !(1.0 / rate_per_usd).is_normal() {
        return Err(AbacusFfiError::invalid_argument(format!(
            "rate for {code} must be a positive, finite number (got {rate_per_usd})"
        )));
    }
    Ok(())
}

fn validate_currency_code(code: &str) -> Result<(), AbacusFfiError> {
    if code == "USD" {
        return Err(AbacusFfiError::invalid_argument(
            "USD is the base currency; its rate is always 1",
        ));
    }
    if !abacus::currency::FIXED_EXCHANGE_RATES
        .iter()
        .any(|def| def.code == code)
    {
        return Err(AbacusFfiError::invalid_argument(format!(
            "'{code}' is not a supported currency code"
        )));
    }
    Ok(())
}

// MARK: - Lock-Free Shared One-Shot Evaluation
//
// The shared engine is read-only: assignments throw `AssignmentNotSupported`. Create an
// `AbacusEngine` to define variables.

/// Evaluates an expression using the process-wide shared standard engine without acquiring any lock.
#[uniffi::export]
pub fn evaluate_shared(expr: &str) -> Result<CalculationResult, AbacusFfiError> {
    if is_assignment(expr) {
        return Err(AbacusFfiError::assignment_not_supported());
    }
    let engine = abacus::Abacus::shared();
    let eval_res = engine
        .eval_detailed(expr)
        .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
    Ok(build_calculation_result(engine, &eval_res))
}

/// Evaluates an expression to its display string using the process-wide shared standard engine.
#[uniffi::export]
pub fn eval_shared(expr: &str) -> Result<String, AbacusFfiError> {
    if is_assignment(expr) {
        return Err(AbacusFfiError::assignment_not_supported());
    }
    let engine = abacus::Abacus::shared();
    engine
        .eval_to_string(expr)
        .map_err(|e| located_error(engine, expr, e))
}

/// Evaluates an expression to its raw scalar value using the process-wide shared standard engine,
/// avoiding string formatting entirely.
#[uniffi::export]
pub fn eval_scalar_shared(expr: &str) -> Result<Option<f64>, AbacusFfiError> {
    if is_assignment(expr) {
        return Err(AbacusFfiError::assignment_not_supported());
    }
    let engine = abacus::Abacus::shared();
    let eval_res = engine
        .eval(expr)
        .map_err(|e| located_error(engine, expr, e))?;
    Ok(extract_scalar(&eval_res))
}

/// Leniently evaluates an expression using the process-wide shared standard engine.
#[uniffi::export]
pub fn eval_lenient_shared(expr: &str) -> Result<CalculationResult, AbacusFfiError> {
    if is_assignment(expr) {
        return Err(AbacusFfiError::assignment_not_supported());
    }
    let engine = abacus::Abacus::shared();
    let eval_res = engine
        .eval_lenient_detailed(expr)
        .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
    Ok(build_calculation_result(engine, &eval_res))
}

/// Thread-safe wrapper around `abacus::Abacus` backed by a read-write lock so concurrent
/// read-only evaluations run in parallel.
#[derive(uniffi::Object)]
pub struct AbacusEngine {
    inner: RwLock<abacus::Abacus>,
}

impl Default for AbacusEngine {
    fn default() -> Self {
        Self::new()
    }
}

impl AbacusEngine {
    // A panic while the write lock is held poisons it. The engine's state is still valid (a panic
    // can at worst leave one assignment half-applied), so recover instead of failing every later
    // call.
    fn read(&self) -> Result<std::sync::RwLockReadGuard<'_, abacus::Abacus>, AbacusFfiError> {
        Ok(self.inner.read().unwrap_or_else(|e| e.into_inner()))
    }

    fn write(&self) -> Result<std::sync::RwLockWriteGuard<'_, abacus::Abacus>, AbacusFfiError> {
        Ok(self.inner.write().unwrap_or_else(|e| e.into_inner()))
    }

    /// Runs an assignment under the write lock.
    fn assign(
        &self,
        expr: &str,
    ) -> Result<(abacus::EvalResult, AbacusEngineGuard<'_>), AbacusFfiError> {
        let mut engine = self.write()?;
        let eval_res = engine
            .eval_mut_detailed(expr)
            .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
        Ok((eval_res, engine))
    }

    /// Lenient assignment: tries the strict assignment first (keeps full precision), then
    /// falls back to evaluating the right-hand side leniently (`x = 50 + 20 +`).
    fn assign_lenient(
        &self,
        expr: &str,
    ) -> Result<(abacus::EvalResult, AbacusEngineGuard<'_>), AbacusFfiError> {
        let mut engine = self.write()?;
        let strict_err = match engine.eval_mut_detailed(expr) {
            Ok(res) => return Ok((res, engine)),
            Err(diag) => AbacusFfiError::from_diagnostic(diag, Some(expr)),
        };
        let Some((name, rhs)) = abacus::split_assignment(expr) else {
            return Err(strict_err);
        };
        match engine.eval_lenient_detailed(rhs) {
            Ok(res) => {
                engine.set_variable(name.trim().to_string(), res.clone());
                Ok((res, engine))
            }
            Err(_) => Err(strict_err),
        }
    }
}

type AbacusEngineGuard<'a> = std::sync::RwLockWriteGuard<'a, abacus::Abacus>;

#[uniffi::export]
impl AbacusEngine {
    /// Create a new `AbacusEngine` pre-loaded with standard SI units,
    /// currencies, and mathematical constants.
    #[uniffi::constructor]
    pub fn new() -> Self {
        Self {
            inner: RwLock::new(abacus::Abacus::standard()),
        }
    }

    // MARK: - Evaluation

    /// Evaluates a mathematical expression or variable assignment string.
    pub fn evaluate(&self, expr: &str) -> Result<CalculationResult, AbacusFfiError> {
        if is_assignment(expr) {
            let (eval_res, engine) = self.assign(expr)?;
            Ok(build_calculation_result(&engine, &eval_res))
        } else {
            let engine = self.read()?;
            let eval_res = engine
                .eval_detailed(expr)
                .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
            Ok(build_calculation_result(&engine, &eval_res))
        }
    }

    /// Fast path: evaluates an expression or assignment and returns only the formatted display string,
    /// skipping separate unit rendering and record marshaling.
    pub fn eval_display(&self, expr: &str) -> Result<String, AbacusFfiError> {
        if is_assignment(expr) {
            let (eval_res, engine) = self.assign(expr)?;
            Ok(engine.format_result(&eval_res))
        } else {
            let engine = self.read()?;
            engine
                .eval_to_string(expr)
                .map_err(|e| located_error(&engine, expr, e))
        }
    }

    /// Fast path: evaluates an expression or assignment and returns only the raw scalar number,
    /// skipping display formatting and unit rendering completely.
    pub fn eval_scalar(&self, expr: &str) -> Result<Option<f64>, AbacusFfiError> {
        if is_assignment(expr) {
            let (eval_res, _engine) = self.assign(expr)?;
            Ok(extract_scalar(&eval_res))
        } else {
            let engine = self.read()?;
            let eval_res = engine
                .eval(expr)
                .map_err(|e| located_error(&engine, expr, e))?;
            Ok(extract_scalar(&eval_res))
        }
    }

    /// Lenient "as-you-type" evaluation for live launcher/calculator UIs: strips conversational
    /// filler, removes thousands commas, auto-closes unmatched brackets, and trims trailing operators.
    /// Assignments (`x = 7`) define a variable.
    pub fn evaluate_lenient(&self, expr: &str) -> Result<CalculationResult, AbacusFfiError> {
        if is_assignment(expr) {
            let (eval_res, engine) = self.assign_lenient(expr)?;
            return Ok(build_calculation_result(&engine, &eval_res));
        }
        let engine = self.read()?;
        let eval_res = engine
            .eval_lenient_detailed(expr)
            .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
        Ok(build_calculation_result(&engine, &eval_res))
    }

    /// Fast path for lenient evaluation returning only the formatted display string.
    pub fn eval_lenient_display(&self, expr: &str) -> Result<String, AbacusFfiError> {
        if is_assignment(expr) {
            let (eval_res, engine) = self.assign_lenient(expr)?;
            return Ok(engine.format_result(&eval_res));
        }
        let engine = self.read()?;
        let eval_res = engine
            .eval_lenient_detailed(expr)
            .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
        Ok(engine.format_result(&eval_res))
    }

    /// Evaluates `expr` as a scalar and formats it broken down across `units`
    /// (e.g., `"5000 s"` across `["h", "min", "s"]` -> `"1 h 23 min 20 s"`).
    pub fn eval_compound(&self, expr: &str, units: Vec<String>) -> Result<String, AbacusFfiError> {
        let engine = self.read()?;
        let unit_refs: Vec<&str> = units.iter().map(String::as_str).collect();
        engine
            .eval_compound(expr, &unit_refs)
            .map_err(|e| located_error(&engine, expr, e))
    }

    // MARK: - Compiled Expressions

    /// Compiles an expression once for fast repeated evaluation against changing variables/settings.
    pub fn compile(&self, expr: &str) -> Result<Arc<CompiledExpression>, AbacusFfiError> {
        let engine = self.read()?;
        let compiled = engine
            .compile(expr)
            .map_err(|d| AbacusFfiError::from_diagnostic(d, Some(expr)))?;
        Ok(Arc::new(CompiledExpression { inner: compiled }))
    }

    /// Evaluates a previously compiled expression.
    pub fn evaluate_compiled(
        &self,
        compiled: &CompiledExpression,
    ) -> Result<CalculationResult, AbacusFfiError> {
        let engine = self.read()?;
        let eval_res = engine
            .eval_compiled(&compiled.inner)
            .map_err(|e| located_error(&engine, compiled.inner.source(), e))?;
        Ok(build_calculation_result(&engine, &eval_res))
    }

    /// Fast path: evaluates a previously compiled expression to its display string.
    pub fn eval_compiled_display(
        &self,
        compiled: &CompiledExpression,
    ) -> Result<String, AbacusFfiError> {
        let engine = self.read()?;
        let eval_res = engine
            .eval_compiled(&compiled.inner)
            .map_err(|e| located_error(&engine, compiled.inner.source(), e))?;
        Ok(engine.format_result(&eval_res))
    }

    /// Fast path: evaluates a previously compiled expression to its raw scalar number
    /// without formatting strings.
    pub fn eval_compiled_scalar(
        &self,
        compiled: &CompiledExpression,
    ) -> Result<Option<f64>, AbacusFfiError> {
        let engine = self.read()?;
        let eval_res = engine
            .eval_compiled(&compiled.inner)
            .map_err(|e| located_error(&engine, compiled.inner.source(), e))?;
        Ok(extract_scalar(&eval_res))
    }

    // MARK: - Variables & Currencies

    /// Updates currency exchange rates from a JSON string matching the Frankfurter API response format.
    /// Throws without changing any rate if a rate is not a positive, finite number.
    pub fn update_exchange_rates(&self, json_rates: &str) -> Result<(), AbacusFfiError> {
        let rates = abacus::currency::parse_frankfurter_json(json_rates)?;
        for (code, &rate) in &rates {
            validate_rate(code, rate)?;
        }
        let mut engine = self.write()?;
        engine.update_rates_from_json(json_rates)?;
        Ok(())
    }

    /// Sets the exchange rate for a single currency code in units per 1 USD (e.g. `"EUR"`, `0.86`).
    ///
    /// Throws `InvalidArgument` for `USD`, unsupported codes, and rates that are not positive,
    /// finite numbers.
    pub fn set_currency_rate(&self, code: &str, rate_per_usd: f64) -> Result<(), AbacusFfiError> {
        validate_currency_code(code)?;
        validate_rate(code, rate_per_usd)?;
        let mut engine = self.write()?;
        engine.set_currency_rate(code, rate_per_usd);
        Ok(())
    }

    /// Sets a dimensionless scalar variable directly (avoids parsing; keeps compiled expressions valid).
    ///
    /// Throws `InvalidArgument` if `name` is not an identifier, is a reserved word, or names a
    /// unit or function, or if `value` is NaN or infinite.
    pub fn set_variable_scalar(&self, name: String, value: f64) -> Result<(), AbacusFfiError> {
        if !value.is_finite() {
            return Err(AbacusFfiError::invalid_argument(format!(
                "value for '{name}' must be finite (got {value})"
            )));
        }
        let mut engine = self.write()?;
        validate_variable_name(&engine, &name)?;
        engine.set_variable(name, value);
        Ok(())
    }

    /// Removes a single variable by name.
    pub fn remove_variable(&self, name: &str) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.remove_variable(name);
    }

    /// Removes all variables including standard mathematical constants.
    pub fn clear_variables(&self) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.clear_variables();
    }

    /// Resets user-defined variables back to standard mathematical constants (pi, e, tau, phi).
    pub fn reset_variables(&self) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.reset_standard_variables();
    }

    // MARK: - Configuration Settings

    pub fn set_angle_mode(&self, mode: AngleMode) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_angle_mode(mode.into());
    }

    pub fn angle_mode(&self) -> AngleMode {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.angle_mode().into()
    }

    pub fn set_notation(&self, notation: Notation) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_notation(notation.into());
    }

    pub fn notation(&self) -> Notation {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.notation().into()
    }

    pub fn set_unit_style(&self, style: UnitStyle) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_unit_style(style.into());
    }

    pub fn unit_style(&self) -> UnitStyle {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.unit_style().into()
    }

    pub fn set_thousands_separator(&self, enabled: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_thousands_separator(enabled);
    }

    pub fn thousands_separator(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.thousands_separator()
    }

    pub fn set_decimal_places(&self, places: Option<u32>) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_decimal_places(places.map(|p| p as usize));
    }

    pub fn decimal_places(&self) -> Option<u32> {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.decimal_places().map(|p| p as u32)
    }

    pub fn set_strict_dimensions(&self, strict: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_strict_dimensions(strict);
    }

    pub fn strict_dimensions(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.strict_dimensions()
    }

    pub fn set_auto_derived_units(&self, enabled: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_auto_derived_units(enabled);
    }

    pub fn auto_derived_units(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.auto_derived_units()
    }

    pub fn set_implicit_multiplication(&self, enabled: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_implicit_multiplication(enabled);
    }

    pub fn implicit_multiplication(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.implicit_multiplication()
    }

    /// How decimals are written in input (`1.5` or `1,5`).
    pub fn set_decimal_separator(&self, separator: DecimalSeparator) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_decimal_separator(separator.into());
    }

    pub fn decimal_separator(&self) -> DecimalSeparator {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.decimal_separator().into()
    }

    /// Duration input for timer fields: `m` is minutes and adjacent durations add
    /// (`1h 30m` is 90 minutes). Off by default, so `m` is meters.
    pub fn set_duration_input(&self, enabled: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_duration_input(enabled);
    }

    pub fn duration_input(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.duration_input()
    }

    pub fn set_snap_cancellation(&self, enabled: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_snap_cancellation(enabled);
    }

    pub fn snap_cancellation(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.snap_cancellation()
    }

    pub fn set_date_format(&self, format: DateFormat) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_date_format(format.into());
    }

    pub fn date_format(&self) -> DateFormat {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.date_format().into()
    }

    pub fn set_weekend_days(&self, weekend: WeekendDays) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_weekend(weekend.into());
    }

    pub fn weekend_days(&self) -> WeekendDays {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.weekend().into()
    }

    /// Sets the default timezone by abbreviation, city, IANA name, or UTC offset string
    /// (e.g. `"EST"`, `"Tokyo"`, `"America/New_York"`, `"+05:30"`). Pass `None` to reset to UTC.
    pub fn set_default_timezone(&self, timezone: Option<String>) -> Result<(), AbacusFfiError> {
        let parsed = match timezone {
            Some(tz_str) => Some(abacus::TimeZone::parse(&tz_str)?),
            None => None,
        };
        let mut engine = self.write()?;
        engine.set_default_timezone(parsed);
        Ok(())
    }

    /// Sets the default timezone directly from a display name and fixed UTC offset in minutes.
    ///
    /// The offset never changes (no daylight saving time); prefer `set_default_timezone` with an
    /// IANA identifier for real locations. Throws `InvalidArgument` for an empty name or an offset
    /// outside ±14 hours.
    pub fn set_default_timezone_offset(
        &self,
        name: String,
        offset_minutes: i32,
    ) -> Result<(), AbacusFfiError> {
        let tz = abacus::TimeZone::new(name, offset_minutes)
            .map_err(|e| AbacusFfiError::invalid_argument(e.to_string()))?;
        let mut engine = self.write()?;
        engine.set_default_timezone(tz);
        Ok(())
    }

    /// Sets the default timezone from a zone's observed daylight-saving transitions, for zones
    /// the engine doesn't know by name (callers read these from their platform's tz database).
    ///
    /// `daylight_start_utc` and `daylight_end_utc` are the UTC instants (seconds since the epoch)
    /// daylight saving starts and ends in `year`; for southern-hemisphere zones the start falls
    /// after the end. They must match one of the engine's daylight-saving rules (US/Canada,
    /// Europe, south-eastern Australia, New Zealand, Egypt); otherwise this throws
    /// `InvalidArgument` and leaves the default timezone unchanged.
    #[allow(clippy::too_many_arguments)]
    pub fn set_default_timezone_with_daylight_saving(
        &self,
        standard_name: String,
        standard_offset_minutes: i32,
        daylight_name: String,
        year: i32,
        daylight_start_utc: i64,
        daylight_end_utc: i64,
    ) -> Result<(), AbacusFfiError> {
        let rule = abacus::DstRule::matching(
            year,
            standard_offset_minutes,
            daylight_start_utc.saturating_mul(1000),
            daylight_end_utc.saturating_mul(1000),
        )
        .ok_or_else(|| {
            AbacusFfiError::invalid_argument(format!(
                "no supported daylight-saving rule matches {standard_name}/{daylight_name} in {year}"
            ))
        })?;
        let tz =
            abacus::TimeZone::with_dst(standard_name, standard_offset_minutes, rule, daylight_name)
                .map_err(|e| AbacusFfiError::invalid_argument(e.to_string()))?;
        let mut engine = self.write()?;
        engine.set_default_timezone(tz);
        Ok(())
    }

    /// Enables common speed unit display overrides (`"mi/h"` -> `"mph"`, `"km/h"` -> `"kmph"`).
    pub fn enable_common_speed_overrides(&self) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.enable_common_speed_overrides();
    }

    /// Displays unit string `pattern` as `replacement` (e.g. `"mi/h"` -> `"mph"`).
    pub fn set_unit_display_override(&self, pattern: String, replacement: String) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_unit_display_override(pattern, replacement);
    }

    /// Clears all custom unit display overrides.
    pub fn clear_unit_display_overrides(&self) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.clear_unit_display_overrides();
    }
}

#[uniffi::export]
impl AbacusEngine {
    /// Returns sorted, non-overlapping UTF-8 byte spans for theme-agnostic syntax highlighting,
    /// or no spans if the engine panics.
    pub fn highlight(&self, expr: &str) -> Vec<HighlightSpan> {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        or_on_panic(Vec::new(), || {
            abacus::editor::highlight(&engine, expr)
                .into_iter()
                .map(|(span, kind)| HighlightSpan {
                    start: span.start as u32,
                    end: span.end as u32,
                    kind: kind.into(),
                })
                .collect()
        })
    }

    /// Returns dimension-aware tab-completion candidates at `cursor_byte` (UTF-8 byte offset), or
    /// no candidates if the engine panics.
    pub fn completions(&self, line: &str, cursor_byte: u32) -> CompletionResult {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        // Snap an offset inside a multi-byte character back to that character's start, and
        // clamp past-the-end offsets, instead of treating them as the end of the line.
        let mut cursor = (cursor_byte as usize).min(line.len());
        while !line.is_char_boundary(cursor) {
            cursor -= 1;
        }
        let empty = CompletionResult {
            start_byte: cursor as u32,
            items: Vec::new(),
        };
        or_on_panic(empty, || {
            let (start, items) = abacus::editor::completions(&engine, line, cursor);
            CompletionResult {
                start_byte: start as u32,
                items: items
                    .into_iter()
                    .map(|c| CompletionItem {
                        name: c.name,
                        kind: c.kind.into(),
                        detail: c.detail,
                    })
                    .collect(),
            }
        })
    }

    pub fn set_significant_figures(&self, sig_figs: Option<u32>) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_significant_figures(sig_figs.map(|s| s as usize));
    }

    pub fn significant_figures(&self) -> Option<u32> {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.significant_figures().map(|s| s as u32)
    }

    pub fn set_follow_significant_figures(&self, enabled: bool) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_follow_significant_figures(enabled);
    }

    pub fn follow_significant_figures(&self) -> bool {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.follow_significant_figures()
    }

    pub fn set_interval_style(&self, style: Option<IntervalStyle>) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_interval_style(style.map(Into::into));
    }

    pub fn interval_style(&self) -> Option<IntervalStyle> {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        engine.interval_style().map(Into::into)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn or_on_panic_returns_fallback() {
        assert_eq!(or_on_panic(1, || 2), 2);
        assert_eq!(or_on_panic(1, || panic!("engine bug")), 1);
    }

    #[test]
    fn engine_recovers_from_poisoned_lock() {
        let engine = AbacusEngine::new();
        let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            let _guard = engine.inner.write().unwrap();
            panic!("engine bug");
        }));
        assert!(engine.inner.is_poisoned());
        assert_eq!(engine.eval_display("1 + 2").unwrap(), "3");
        engine.set_variable_scalar("x".into(), 2.0).unwrap();
        assert_eq!(engine.eval_display("x * 3").unwrap(), "6");
    }
}
