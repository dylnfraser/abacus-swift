# Changelog

## Unreleased

### Added

- Upgraded `abacus` engine to `0.2.0` (`32ba2cc`), bringing the bytecode VM, city & IANA timezone aliases, base literals & radix conversions (`0xFF`, `255 in hex`/`bin`/`oct`/`dec`), thousands grouping, compound unit breakdown, lenient evaluation, binary-size and hot-path optimizations, and theme-agnostic editor helpers.
- Lock-free static one-shot evaluation helpers (`Abacus.evaluate(_:)`, `Abacus.eval(_:)`, `Abacus.scalar(_:)`, `Abacus.evaluateLenient(_:)`) backed by `abacus::Abacus::shared()`.
- Compiled expression API (`compile(_:)`, `evaluate(_:)`, `eval(_:)`, `scalar(_:)`, and `setVariable(_:value:)`) backed by the bytecode VM for fast repeated evaluation.
- Lenient as-you-type evaluation (`evaluateLenient(_:)`, `evalLenient(_:)`) and compound unit breakdown (`evalCompound(_:units:)`).
- Syntax highlighting (`highlight(_:)`) and dimension-aware autocomplete (`completions(for:cursor:)` / `completions(for:cursorByte:)`).
- Full engine configuration API on `Abacus` and `AbacusSession`: `angleMode`, `notation`, `unitStyle`, `thousandsSeparator`, `decimalPlaces`, `significantFigures`, `followSignificantFigures`, `strictDimensions`, `autoDerivedUnits`, `implicitMultiplication`, `snapCancellation`, `intervalStyle`, `dateFormat`, `weekendDays`, `setDefaultTimezone(_:)` (accepting both strings and `Foundation.TimeZone`), `Abacus(timeZone:)`, speed/unit display overrides, and `setCurrencyRate(_:ratePerUSD:)`.
- New `AbacusFfiError` cases: `UnknownFunction(String)` and `UnexpectedCharacter(String)`.
- New `AbacusLite` SwiftPM product (`AbacusLite.xcframework`), built with `abacus`'s lightweight `launcher` preset (`units`, `currencies`, `date`, `number-scales`), `release-small` (`opt-level = "z"`, `panic = "abort"`), and nightly `-Z build-std=std,panic_abort` + `-C panic=immediate-abort`.
- Added `--variant full|lite|all` (`--full`, `--lite`) and `--small` flags to `scripts/build-xcframework.sh`.

### Changed

- Pure reciprocal units now default to `UnitStyle.mixed` (negative exponents, e.g. `"0.2 s^-1"` for `1 / 5 s to 1/s`). Set `abacus.unitStyle = .fractional` to format pure reciprocals as `"1/s"`.
- `now` and `today` now default to UTC; pass a `Foundation.TimeZone` via `Abacus(timeZone: .current)` or `setDefaultTimezone(_:)` for local time.
- Switched `AbacusEngine`'s internal lock from `Mutex` to `RwLock` so concurrent read-only evaluations, highlighting, and completions run in parallel.
- Added dedicated FFI fast paths for `eval(_:)` and `scalar(_:)` to avoid unnecessary string formatting and struct marshaling across the FFI boundary.
- Optimized release builds (`lto = "fat"`, `codegen-units = 1`, `strip = "debuginfo"`, `overflow-checks = false`), gated `uniffi/cli` behind a host-only `bindgen` feature, and removed unused `live-rates` (`curl`) from the Rust crate, reducing `Abacus.xcframework` size by ~74% (146 MB → 38 MB).

### Previous Changes

- Products of units with the same dimension are merged into the first unit written: `3 km * 4 m` returns `unit` `"km^2"` and `scalarValue` `0.012` (previously `"km*m"` and `12`). Units in the denominator are merged the same way: `100 km/h / 5 s` returns `"72000 km/h^2"`.
- Integer powers of a unit render as plain exponents: `(5 m)^2` returns `unit` `"m^2"` (previously `"(m)^2"`).
- An explicit target unit is kept as written (`1 km * 1 m to km*m` returns `"1 km*m"`), currencies and business days are not merged, and units whose scales differ by more than 10⁶ are not merged.
- The `abacus` dependency is pinned to an exact commit, and `scripts/build-xcframework.sh` builds with `--locked`.
