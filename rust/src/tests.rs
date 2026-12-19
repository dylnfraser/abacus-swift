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

#[test]
fn panicking_setter_leaves_engine_usable() {
    let engine = AbacusEngine::new();
    engine.update(|_| panic!("engine bug"));
    assert!(!engine.inner.is_poisoned());
    assert_eq!(engine.get(0, |_| panic!("engine bug")), 0);
    assert_eq!(engine.eval_display("1 + 2").unwrap(), "3");
}

/// The getters fall back to these values if the engine panics, so they must match a new engine.
#[test]
fn getter_fallbacks_match_engine_defaults() {
    let e = AbacusEngine::new();
    assert_eq!(e.angle_mode(), AngleMode::Radians);
    assert_eq!(e.notation(), Notation::Standard);
    assert_eq!(e.unit_style(), UnitStyle::Mixed);
    assert!(!e.thousands_separator());
    assert_eq!(e.decimal_places(), None);
    assert!(!e.strict_dimensions());
    assert!(e.auto_derived_units());
    assert!(e.implicit_multiplication());
    assert_eq!(e.decimal_separator(), DecimalSeparator::Period);
    assert!(!e.duration_input());
    assert!(e.snap_cancellation());
    assert_eq!(e.date_format(), DateFormat::MonthDayYear);
    assert_eq!(e.weekend_days(), WeekendDays::SaturdaySunday);
    assert_eq!(e.significant_figures(), None);
    assert!(!e.follow_significant_figures());
    assert_eq!(e.interval_style(), None);
}
