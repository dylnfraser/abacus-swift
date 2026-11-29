use std::sync::{Arc, RwLock};

uniffi::setup_scaffolding!();

/// Error types emitted during Abacus evaluation or state manipulation.
#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum AbacusFfiError {
    #[error("Unknown unit: {0}")]
    UnknownUnit(String),
    #[error("Unknown function: {0}")]
    UnknownFunction(String),
    #[error("Unexpected character: {0}")]
    UnexpectedCharacter(String),
    #[error("Incompatible dimensions")]
    IncompatibleDimensions,
    #[error("Incompatible function arguments")]
    IncompatibleFunctionArguments,
    #[error("Cannot perform operation on affine units: {0}")]
    AffineUnitOperation(String),
    #[error("Unexpected token: {0}")]
    UnexpectedToken(String),
    #[error("Unexpected end of expression")]
    UnexpectedEnd,
    #[error("Unclosed parenthesis")]
    UnclosedParen,
    #[error("Unclosed bracket in interval")]
    UnclosedBracket,
    #[error("Interval values cannot be passed as function arguments")]
    IntervalInFunction,
    #[error("Invalid date: {0}")]
    InvalidDate(String),
    #[error("Invalid number format: {0}")]
    InvalidNumber(String),
    #[error("Incompatible operator type: {0}")]
    IncompatibleOperatorType(String),
    #[error("Incompatible with conversion: {0}")]
    IncompatibleWithConversion(String),
    #[error("Maximum recursion depth exceeded")]
    RecursionLimitExceeded,
    #[error("Maximum exponent limit exceeded")]
    ExponentLimitExceeded,
    #[error("Undefined variable: {0}")]
    UndefinedVariable(String),
    #[error("Evaluation error: {0}")]
    EvaluationError(String),
    #[error("Currency rate error: {0}")]
    CurrencyRateError(String),
    #[error("Lock error: {0}")]
    LockError(String),
}

impl From<abacus::AbacusError> for AbacusFfiError {
    fn from(err: abacus::AbacusError) -> Self {
        match err {
            abacus::AbacusError::UnknownUnit(u) => AbacusFfiError::UnknownUnit(u),
            abacus::AbacusError::UnknownFunction(f) => AbacusFfiError::UnknownFunction(f),
            abacus::AbacusError::UnexpectedCharacter(c) => {
                AbacusFfiError::UnexpectedCharacter(c.to_string())
            }
            abacus::AbacusError::IncompatibleDimensions => AbacusFfiError::IncompatibleDimensions,
            abacus::AbacusError::IncompatibleFunctionArguments => {
                AbacusFfiError::IncompatibleFunctionArguments
            }
            abacus::AbacusError::AffineUnitOperation(op) => {
                AbacusFfiError::AffineUnitOperation(op.to_string())
            }
            abacus::AbacusError::UnexpectedToken(t) => AbacusFfiError::UnexpectedToken(t),
            abacus::AbacusError::UnexpectedEnd => AbacusFfiError::UnexpectedEnd,
            abacus::AbacusError::UnclosedParen => AbacusFfiError::UnclosedParen,
            abacus::AbacusError::UnclosedBracket => AbacusFfiError::UnclosedBracket,
            abacus::AbacusError::IntervalInFunction => AbacusFfiError::IntervalInFunction,
            abacus::AbacusError::InvalidDate(d) => AbacusFfiError::InvalidDate(d),
            abacus::AbacusError::InvalidNumber(n) => AbacusFfiError::InvalidNumber(n),
            abacus::AbacusError::IncompatibleOperatorType(o) => {
                AbacusFfiError::IncompatibleOperatorType(o)
            }
            abacus::AbacusError::IncompatibleWithConversion(c) => {
                AbacusFfiError::IncompatibleWithConversion(c)
            }
            abacus::AbacusError::RecursionLimitExceeded => AbacusFfiError::RecursionLimitExceeded,
            abacus::AbacusError::ExponentLimitExceeded => AbacusFfiError::ExponentLimitExceeded,
            abacus::AbacusError::UndefinedVariable(v) => AbacusFfiError::UndefinedVariable(v),
            abacus::AbacusError::EvaluationError(e) => AbacusFfiError::EvaluationError(e),
            abacus::AbacusError::CurrencyRateError(c) => AbacusFfiError::CurrencyRateError(c),
            _ => AbacusFfiError::EvaluationError(err.to_string()),
        }
    }
}

impl From<abacus::Diagnostic> for AbacusFfiError {
    fn from(diag: abacus::Diagnostic) -> Self {
        Self::from(diag.into_error())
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
#[cfg(feature = "full")]
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum IntervalStyle {
    Bracket,
    Range,
}

#[cfg(feature = "full")]
impl From<IntervalStyle> for abacus::IntervalStyle {
    fn from(s: IntervalStyle) -> Self {
        match s {
            IntervalStyle::Bracket => Self::Bracket,
            IntervalStyle::Range => Self::Range,
        }
    }
}

#[cfg(feature = "full")]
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
#[cfg(feature = "full")]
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

#[cfg(feature = "full")]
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
#[cfg(feature = "full")]
#[derive(uniffi::Record, Debug, Clone, Copy, PartialEq, Eq)]
pub struct HighlightSpan {
    pub start: u32,
    pub end: u32,
    pub kind: HighlightKind,
}

/// Category of an autocomplete candidate.
#[cfg(feature = "full")]
#[derive(uniffi::Enum, Debug, Clone, Copy, PartialEq, Eq)]
pub enum CompletionKind {
    Variable,
    Function,
    Operator,
    Unit,
}

#[cfg(feature = "full")]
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
#[cfg(feature = "full")]
#[derive(uniffi::Record, Debug, Clone, PartialEq, Eq)]
pub struct CompletionItem {
    pub name: String,
    pub kind: CompletionKind,
    pub detail: String,
}

/// Autocomplete results and the UTF-8 byte offset where replacement begins.
#[cfg(feature = "full")]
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
    pub scalar_value: Option<f64>,
    pub unit: Option<String>,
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

#[inline]
fn is_assignment(expr: &str) -> bool {
    let trimmed = expr.trim();
    if let Some((ident, rhs)) = trimmed.split_once('=') {
        let ident = ident.trim();
        let is_ident = !ident.is_empty()
            && ident.starts_with(|c: char| c.is_alphabetic() || c == '_')
            && ident.chars().all(|c| c.is_alphanumeric() || c == '_');
        is_ident && !rhs.starts_with('=')
    } else {
        false
    }
}

#[inline]
fn render_unit_styled(
    unit_expr: &abacus::UnitExpr,
    style: abacus::UnitStyle,
) -> Option<String> {
    if unit_expr.numerator.is_empty() && unit_expr.denominator.is_empty() {
        return None;
    }
    if unit_expr.denominator.is_empty() {
        if let [sym] = unit_expr.numerator.as_slice() {
            let s = sym.as_str();
            return if s.is_empty() { None } else { Some(s.to_string()) };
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
    let (kind, scalar_value, unit) = match eval_res {
        abacus::EvalResult::Scalar(val) => (
            ResultKind::Scalar,
            Some(val.amount()),
            render_unit_styled(&val.unit.display, style),
        ),
        #[cfg(feature = "full")]
        abacus::EvalResult::Interval(interval) => (
            ResultKind::Interval,
            None,
            render_unit_styled(&interval.lo.unit.display, style),
        ),
        abacus::EvalResult::Date(_) => (ResultKind::Date, None, None),
        #[cfg(feature = "full")]
        abacus::EvalResult::Hash(_) => (ResultKind::Hash, None, None),
    };

    CalculationResult {
        display,
        kind,
        scalar_value,
        unit,
    }
}

#[inline]
fn extract_scalar(eval_res: &abacus::EvalResult) -> Option<f64> {
    match eval_res {
        abacus::EvalResult::Scalar(val) => Some(val.amount()),
        _ => None,
    }
}

// MARK: - Lock-Free Shared One-Shot Evaluation

/// Evaluates an expression using the process-wide shared standard engine without acquiring any lock.
#[uniffi::export]
pub fn evaluate_shared(expr: &str) -> Result<CalculationResult, AbacusFfiError> {
    let engine = abacus::Abacus::shared();
    let eval_res = engine.eval(expr)?;
    Ok(build_calculation_result(engine, &eval_res))
}

/// Evaluates an expression to its display string using the process-wide shared standard engine.
#[uniffi::export]
pub fn eval_shared(expr: &str) -> Result<String, AbacusFfiError> {
    Ok(abacus::Abacus::shared().eval_to_string(expr)?)
}

/// Evaluates an expression to its raw scalar value using the process-wide shared standard engine,
/// avoiding string formatting entirely.
#[uniffi::export]
pub fn eval_scalar_shared(expr: &str) -> Result<Option<f64>, AbacusFfiError> {
    let eval_res = abacus::Abacus::shared().eval(expr)?;
    Ok(extract_scalar(&eval_res))
}

/// Leniently evaluates an expression using the process-wide shared standard engine.
#[uniffi::export]
pub fn eval_lenient_shared(expr: &str) -> Result<CalculationResult, AbacusFfiError> {
    let engine = abacus::Abacus::shared();
    let eval_res = engine.eval_lenient(expr)?;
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
            let mut engine = self
                .inner
                .write()
                .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
            let eval_res = engine.eval_mut(expr)?;
            Ok(build_calculation_result(&engine, &eval_res))
        } else {
            let engine = self
                .inner
                .read()
                .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
            let eval_res = engine.eval(expr)?;
            Ok(build_calculation_result(&engine, &eval_res))
        }
    }

    /// Fast path: evaluates an expression or assignment and returns only the formatted display string,
    /// skipping separate unit rendering and record marshaling.
    pub fn eval_display(&self, expr: &str) -> Result<String, AbacusFfiError> {
        if is_assignment(expr) {
            let mut engine = self
                .inner
                .write()
                .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
            let eval_res = engine.eval_mut(expr)?;
            Ok(engine.format_result(&eval_res))
        } else {
            let engine = self
                .inner
                .read()
                .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
            Ok(engine.eval_to_string(expr)?)
        }
    }

    /// Fast path: evaluates an expression or assignment and returns only the raw scalar number,
    /// skipping display formatting and unit rendering completely.
    pub fn eval_scalar(&self, expr: &str) -> Result<Option<f64>, AbacusFfiError> {
        if is_assignment(expr) {
            let mut engine = self
                .inner
                .write()
                .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
            let eval_res = engine.eval_mut(expr)?;
            Ok(extract_scalar(&eval_res))
        } else {
            let engine = self
                .inner
                .read()
                .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
            let eval_res = engine.eval(expr)?;
            Ok(extract_scalar(&eval_res))
        }
    }

    /// Lenient "as-you-type" evaluation for live launcher/calculator UIs: strips conversational
    /// filler, removes thousands commas, auto-closes unmatched brackets, and trims trailing operators.
    pub fn evaluate_lenient(&self, expr: &str) -> Result<CalculationResult, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let eval_res = engine.eval_lenient(expr)?;
        Ok(build_calculation_result(&engine, &eval_res))
    }

    /// Fast path for lenient evaluation returning only the formatted display string.
    pub fn eval_lenient_display(&self, expr: &str) -> Result<String, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let eval_res = engine.eval_lenient(expr)?;
        Ok(engine.format_result(&eval_res))
    }

    /// Evaluates `expr` as a scalar and formats it broken down across `units`
    /// (e.g., `"5000 s"` across `["h", "min", "s"]` -> `"1 h 23 min 20 s"`).
    pub fn eval_compound(
        &self,
        expr: &str,
        units: Vec<String>,
    ) -> Result<String, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let unit_refs: Vec<&str> = units.iter().map(String::as_str).collect();
        Ok(engine.eval_compound(expr, &unit_refs)?)
    }

    // MARK: - Compiled Expressions

    /// Compiles an expression once for fast repeated evaluation against changing variables/settings.
    pub fn compile(&self, expr: &str) -> Result<Arc<CompiledExpression>, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let compiled = engine.compile(expr)?;
        Ok(Arc::new(CompiledExpression { inner: compiled }))
    }

    /// Evaluates a previously compiled expression.
    pub fn evaluate_compiled(
        &self,
        compiled: &CompiledExpression,
    ) -> Result<CalculationResult, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let eval_res = engine.eval_compiled(&compiled.inner)?;
        Ok(build_calculation_result(&engine, &eval_res))
    }

    /// Fast path: evaluates a previously compiled expression to its display string.
    pub fn eval_compiled_display(
        &self,
        compiled: &CompiledExpression,
    ) -> Result<String, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let eval_res = engine.eval_compiled(&compiled.inner)?;
        Ok(engine.format_result(&eval_res))
    }

    /// Fast path: evaluates a previously compiled expression to its raw scalar number
    /// without formatting strings.
    pub fn eval_compiled_scalar(
        &self,
        compiled: &CompiledExpression,
    ) -> Result<Option<f64>, AbacusFfiError> {
        let engine = self
            .inner
            .read()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        let eval_res = engine.eval_compiled(&compiled.inner)?;
        Ok(extract_scalar(&eval_res))
    }

    // MARK: - Variables & Currencies

    /// Updates currency exchange rates from a JSON string matching the Frankfurter API response format.
    pub fn update_exchange_rates(&self, json_rates: &str) -> Result<(), AbacusFfiError> {
        let mut engine = self
            .inner
            .write()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        engine.update_rates_from_json(json_rates)?;
        Ok(())
    }

    /// Sets the exchange rate for a single currency code in units per 1 USD (e.g. `"EUR"`, `0.86`).
    pub fn set_currency_rate(&self, code: &str, rate_per_usd: f64) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_currency_rate(code, rate_per_usd);
    }

    /// Sets a dimensionless scalar variable directly (avoids parsing; keeps compiled expressions valid).
    pub fn set_variable_scalar(&self, name: String, value: f64) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_variable(name, value);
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
        let mut engine = self
            .inner
            .write()
            .map_err(|e| AbacusFfiError::LockError(e.to_string()))?;
        engine.set_default_timezone(parsed);
        Ok(())
    }

    /// Sets the default timezone directly from a display name and fixed UTC offset in minutes.
    pub fn set_default_timezone_offset(&self, name: String, offset_minutes: i32) {
        let mut engine = self.inner.write().unwrap_or_else(|e| e.into_inner());
        engine.set_default_timezone(abacus::TimeZone::new(name, offset_minutes));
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

#[cfg(feature = "full")]
#[uniffi::export]
impl AbacusEngine {
    /// Returns sorted, non-overlapping UTF-8 byte spans for theme-agnostic syntax highlighting.
    pub fn highlight(&self, expr: &str) -> Vec<HighlightSpan> {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        abacus::editor::highlight(&engine, expr)
            .into_iter()
            .map(|(span, kind)| HighlightSpan {
                start: span.start as u32,
                end: span.end as u32,
                kind: kind.into(),
            })
            .collect()
    }

    /// Returns dimension-aware tab-completion candidates at `cursor_byte` (UTF-8 byte offset).
    pub fn completions(&self, line: &str, cursor_byte: u32) -> CompletionResult {
        let engine = self.inner.read().unwrap_or_else(|e| e.into_inner());
        let (start, items) = abacus::editor::completions(&engine, line, cursor_byte as usize);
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
