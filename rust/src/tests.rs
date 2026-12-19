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

/// Swift runs work off the main thread on 512 KB stacks. Deeply nested input must hit the
/// engine's recursion limit, not overflow the stack (which aborts the process).
#[test]
fn deep_nesting_fits_a_512_kb_stack() {
    const DEPTH: usize = 100_000;
    let inputs = [
        format!("{}1{}", "(".repeat(DEPTH), ")".repeat(DEPTH)),
        "(".repeat(DEPTH),
        format!("{}1", "-".repeat(DEPTH)),
        format!("2{}", "^2".repeat(DEPTH)),
        format!("{}1{}", "sqrt(".repeat(DEPTH), ")".repeat(DEPTH)),
        format!("{}1{}", "[".repeat(DEPTH), "]".repeat(DEPTH)),
        format!("x = {}1", "-".repeat(DEPTH)),
    ];
    std::thread::Builder::new()
        .stack_size(512 * 1024)
        .spawn(move || {
            let engine = AbacusEngine::new();
            for input in &inputs {
                let _ = engine.evaluate(input);
                let _ = engine.evaluate_lenient(input);
                let _ = engine.compile(input);
                let _ = evaluate_shared(input);
                engine.highlight(input);
                engine.completions(input, input.len() as u32);
            }
        })
        .unwrap()
        .join()
        .expect("deep input panicked or overflowed the stack");
}

/// Random token soup through every entry point and input mode. A panic in a guarded export is
/// swallowed, so a panic hook counts the ones on the fuzzing thread. Set `ABACUS_FUZZ_ITERS` to run
/// longer and `ABACUS_FUZZ_SEED` to vary the inputs.
#[test]
fn random_inputs_do_not_panic() {
    use std::sync::atomic::{AtomicUsize, Ordering};
    static PANICS: AtomicUsize = AtomicUsize::new(0);
    const THREAD: &str = "abacus-fuzz";

    let env = |name: &str, default: u64| {
        std::env::var(name)
            .ok()
            .and_then(|v| v.parse().ok())
            .unwrap_or(default)
    };
    let iters = env("ABACUS_FUZZ_ITERS", 2_000);
    let seed = env("ABACUS_FUZZ_SEED", 0x9E37_79B9_7F4A_7C15) | 1;

    let previous_hook = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        if std::thread::current().name() == Some(THREAD) {
            PANICS.fetch_add(1, Ordering::SeqCst);
        }
        previous_hook(info);
    }));

    let failures = std::thread::Builder::new()
        .name(THREAD.into())
        .spawn(move || {
            let tokens: Vec<&str> =
                "1|0|2.5|1,5|1.234,5|-|+|*|/|^|!|%|(|)|[|]|,|;|=| |m|km|s|h|min|\
                in|to|as|of|x|pi|e|sqrt(|max(|sum(|mean(|sd(|normal(|pmt(|$|€|USD|EUR|hex|bin|\
                0xFF|0b1|1e308|1e-320|°C|°F|µm|today|now|tomorrow|at|noon|9am|UTC|Tokyo|\
                Europe/Paris|EST|+0530|2026-07-01|00:00|years|months|days|what is|#|'|\"|é|日本|\
                🙂|\u{0301}|inf|nan|±|..|1 h 30m|1h30min|_|\t|\n"
                    .split('|')
                    .collect();
            let mut state = seed;
            let mut next = |n: usize| {
                state ^= state << 13;
                state ^= state >> 7;
                state ^= state << 17;
                (state % n as u64) as usize
            };
            let mut failures = Vec::new();
            for _ in 0..iters {
                let input: String = (0..1 + next(12))
                    .map(|_| tokens[next(tokens.len())])
                    .collect();
                let mode = next(8);
                let before = PANICS.load(Ordering::SeqCst);
                exercise(&input, mode);
                if PANICS.load(Ordering::SeqCst) != before {
                    failures.push(format!("mode {mode}: {input:?}"));
                }
            }
            failures
        })
        .unwrap()
        .join()
        .unwrap();
    assert!(
        failures.is_empty(),
        "inputs that panicked:\n{}",
        failures.join("\n")
    );
}

/// Runs `input` through every entry point, with the input modes selected by the bits of `mode`.
fn exercise(input: &str, mode: usize) {
    let engine = AbacusEngine::new();
    if mode & 1 != 0 {
        engine.set_decimal_separator(DecimalSeparator::Comma);
    }
    if mode & 2 != 0 {
        engine.set_duration_input(true);
    }
    if mode & 4 != 0 {
        engine.set_significant_figures(Some(3));
        engine.set_interval_style(Some(IntervalStyle::Range));
    }
    let _ = engine.evaluate(input);
    let _ = engine.evaluate_lenient(input);
    let _ = engine.eval_compound(input, vec!["h".into(), "min".into(), "s".into()]);
    if let Ok(compiled) = engine.compile(input) {
        let _ = engine.evaluate_compiled(&compiled);
    }
    let _ = engine.evaluate(&format!("y = {input}"));
    let _ = evaluate_shared(input);
    engine.highlight(input);
    for cursor in 0..=input.len() as u32 + 1 {
        engine.completions(input, cursor);
    }
}
