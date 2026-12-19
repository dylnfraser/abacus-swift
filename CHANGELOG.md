# Changelog

## 0.4.0

### Breaking

- Removed the `AbacusLite` product and `AbacusLite.xcframework`. Use `Abacus`, which has everything `AbacusLite` had under the same names, plus the full engine, at the cost of a larger binary: replace `.product(name: "AbacusLite", …)` with `.product(name: "Abacus", …)` and `import AbacusLite` with `import Abacus`. SwiftPM's `from: "0.3.0"` allows any version below 1.0.0, so `swift package update` moves those apps to 0.4.0; pin `exact: "0.3.0"` to stay on `AbacusLite`.
- `AbacusErrorCode` has a new case, `.internalError`. A `switch` over `AbacusError.code` without a `default:` must handle it.
- Removed the `--variant`, `--full`, `--lite` and `--small` options from `scripts/build-xcframework.sh`.
- Building from source: removed the `rust/lite` crate, the `full` Cargo feature (its engine features are now always on) and the `release-small` profile. Swift tests no longer read `ABACUS_TEST_VARIANT`.

### Changed

- `.lockFailure` is no longer thrown; the case remains so existing code compiles.
- The release profile sets `panic = "unwind"` explicitly, which panic recovery depends on.
- CI runs the Rust tests in release, including a stack-depth test on a 512 KB stack and a random-input test across every FFI entry point.

### Fixed

- A Rust panic no longer crashes the host app. Throwing calls throw `AbacusError` with the new `.internalError` code instead of UniFFI's internal `rustPanic` error. Non-throwing calls fall back instead of crashing: `highlight` / `completions` return empty results, property getters return the default value, and setters leave the setting unchanged.
- `HighlightSpan.range(in:)` / `nsRange(in:)` return `nil` for a span whose `start` is after its `end` instead of crashing.
- A panic during an assignment no longer leaves the engine throwing `.lockFailure` on every later call; the engine recovers its lock.

## 0.3.0

### Added

- `decimalSeparator` (`.period` or `.comma`) for decimal-comma input: with `.comma`, `"1,5 + 2,5"` is `4`, `.` groups thousands (`1.234,5`), and function arguments are separated with `;` (`max(1,5; 2,5)`). Off by default.
- `durationInput` for timer fields: `m` means minutes and adjacent durations add, so `"1h 30m"` is 90 minutes and `"1h 30m in s"` is 5400 s. Off by default, so `m` is meters.
- Date results expose their timezone and whether a time was given: `CalculationResult.timeZone` (a fixed-offset `TimeZone` at that instant), `dateUtcOffsetSeconds`, `dateTimeZoneName` (`"EDT"`) and `hasTime` / `dateHasTime` (`"tomorrow"` is a whole day, `"tomorrow at 9am"` has a time).
- `at noon` and `at midnight` (`"tomorrow at noon"`).
- README: what redistributing the package and its binaries in an app requires.
- Unspaced runs of quantities split into separate quantities when the whole run isn't a unit (`"1h30min"` reads as `"1h 30min"`).

## 0.2.0

### Breaking

- All throwing APIs now throw `AbacusError` (a struct with a Swift-style `code`, plus `message`, `detail`, `note` and the error's location as `byteRange` / `range(in:)` / `nsRange(in:)`) instead of the generated `AbacusFfiError` with `UpperCamelCase` cases. Match with `catch let e as AbacusError where e.code == .unknownUnit`.
- `setCurrencyRate(_:ratePerUSD:)` now throws for `USD`, unsupported currency codes, and rates that aren't positive, finite numbers (including tiny rates such as `1e-320`, which previously produced `$inf`). `updateExchangeRates(json:)` applies the same rate checks and changes nothing if any rate is invalid.
- `setVariable(_:value:)` now throws for names that aren't identifiers, are reserved words (`in`, `to`, `now`…), or name a unit or function (`m`, `sin`), and for NaN or infinite values.
- `CurrencySync` throws `CurrencySyncError` (`.httpStatus(Int)`, `.responseTooLarge`, `.notHTTP`, `.invalidEncoding`) instead of `URLError(rawValue: statusCode)`, and stops reading responses larger than 256 KB (configurable).
- The low-level `AbacusEngine.setDefaultTimezoneOffset` throws for offsets outside ±14 hours or an empty name.

### Fixed

- `Abacus(timeZone:)`, `AbacusSession(timeZone:)` and `setDefaultTimezone(_: TimeZone?)` follow daylight saving time instead of freezing the offset in effect when they were called. City and IANA names in expressions (`"New York"`, `"Europe/Paris"`) also follow daylight saving (New York in July is EDT, not EST).
- `"1 year 2 months"` is 14 months instead of `0.17 yr²`; calendar units fold like other same-unit sequences (`1 year 2 months 3 days to days`). Adjacent quantities of the same kind that can't be folded (`30 min 1 h`, `$5 $50`) are an error instead of a squared unit.
- Expressions with thousands of repeated units (`1 m m m …`) evaluate in linear rather than quadratic time.
- `evalCompound` formats negative values with one leading sign and rejects values too large to break down instead of dropping units.
- `to` and `as` without a value before them (`"to days"`, `"as EST"`) are errors instead of times relative to now; `"in 3 days"` still works.
- Lenient evaluation handles assignments (`evalLenient("x = 50 + 20 +")`).
- `completions(for:cursorByte:)` snaps an offset inside a multi-byte character back to the character's start instead of treating it as the end of the line.
- Very large `decimalPlaces` / `significantFigures` values are clamped instead of crashing.
- `cargo build --workspace` builds (the `full` feature now enables the engine features it needs).

### Added

- `CalculationResult.lowValue` / `highValue` for intervals, and `dateTimestamp` / `date` for dates.
- `HighlightSpan.range(in:)` / `nsRange(in:)`, `CompletionResult.startIndex(in:)` / `replacementRange(in:cursor:)`, and `AbacusError.range(in:)` / `nsRange(in:)` for converting UTF-8 byte offsets.
- `LICENSE` (MIT) and `THIRD_PARTY_NOTICES.md`.
- CI (`swift test`, Rust build, clippy, workspace build) and a release workflow that publishes the XCFrameworks as release assets referenced by `binaryTarget(url:checksum:)`.

### Engine and build

- The `abacus` engine is pinned to `7e7d14f` (the engine's `audit-fixes` branch, based on `bacd20b`) instead of `32ba2cc`, which was on no branch.
- `AbacusLite` builds with a pinned nightly (`nightly-2026-11-28`).
- The `Abacus` and `AbacusLite` Swift wrappers are one shared source file.

### Previously in this release

#### Added

- Upgraded `abacus` engine to `0.2.0` (`32ba2cc`), bringing the bytecode VM, city & IANA timezone aliases, base literals & radix conversions (`0xFF`, `255 in hex`/`bin`/`oct`/`dec`), thousands grouping, compound unit breakdown, lenient evaluation, binary-size and hot-path optimizations, and theme-agnostic editor helpers.
- Lock-free static one-shot evaluation helpers (`Abacus.evaluate(_:)`, `Abacus.eval(_:)`, `Abacus.scalar(_:)`, `Abacus.evaluateLenient(_:)`) backed by `abacus::Abacus::shared()`.
- Compiled expression API (`compile(_:)`, `evaluate(_:)`, `eval(_:)`, `scalar(_:)`, and `setVariable(_:value:)`) backed by the bytecode VM for fast repeated evaluation.
- Lenient as-you-type evaluation (`evaluateLenient(_:)`, `evalLenient(_:)`) and compound unit breakdown (`evalCompound(_:units:)`).
- Syntax highlighting (`highlight(_:)`) and dimension-aware autocomplete (`completions(for:cursor:)` / `completions(for:cursorByte:)`).
- Full engine configuration API on `Abacus` and `AbacusSession`: `angleMode`, `notation`, `unitStyle`, `thousandsSeparator`, `decimalPlaces`, `significantFigures`, `followSignificantFigures`, `strictDimensions`, `autoDerivedUnits`, `implicitMultiplication`, `snapCancellation`, `intervalStyle`, `dateFormat`, `weekendDays`, `setDefaultTimezone(_:)` (accepting both strings and `Foundation.TimeZone`), `Abacus(timeZone:)`, speed/unit display overrides, and `setCurrencyRate(_:ratePerUSD:)`.
- New `AbacusFfiError` cases: `UnknownFunction(String)` and `UnexpectedCharacter(String)`.
- New `AbacusLite` SwiftPM product (`AbacusLite.xcframework`), built with `abacus`'s lightweight `launcher` preset (`units`, `currencies`, `date`, `number-scales`), `release-small` (`opt-level = "z"`, `panic = "abort"`), and nightly `-Z build-std=std,panic_abort` + `-C panic=immediate-abort`.
- Added `--variant full|lite|all` (`--full`, `--lite`) and `--small` flags to `scripts/build-xcframework.sh`.

#### Changed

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
