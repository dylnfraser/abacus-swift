# abacus-swift

Swift bindings for [`abacus`](https://github.com/dylnfraser/abacus), a unit-aware math engine and interval calculator written in Rust.

Supports dimensional analysis, physical unit reduction, interval arithmetic, currency conversions, dates and city/IANA timezones, number bases, compiled bytecode expressions, lenient live-typing evaluation, and syntax highlighting / autocomplete, with Swift concurrency support (`Sendable` / `actor`).

## Usage

```swift
import Abacus

// Lock-free one-shot evaluation (no instance allocation)
let quick = try Abacus.eval("10 N * 5 m") // "50 J"

// Stateful engine instance (defaults to UTC for dates; pass `timeZone: .current` for local time,
// which follows daylight saving time — see "Time Zones" below)
let abacus = Abacus(timeZone: .current)

// Unit reduction and dimensional arithmetic
let res = try abacus.evaluate("10 N * 5 m")
print(res.display)     // "50 J"
print(res.scalarValue) // Optional(50.0)
print(res.unit)        // Optional("J")

// Intervals
let interval = try abacus.evaluate("[1 m, 2 m] + 50 cm")
print(interval.display)   // "[1.5 m, 2.5 m]"
print(interval.lowValue)  // Optional(1.5)
print(interval.highValue) // Optional(2.5)

// Dates
let launch = try abacus.evaluate("2026-08-07 14:00 UTC")
print(launch.date)        // Optional(2026-08-07 14:00:00 +0000)

// Currency
let eur = try abacus.evaluate("$100 in EUR")
print(eur.display)

// Variable bindings
try abacus.evaluate("mass = 80 kg")
try abacus.evaluate("accel = 9.8 m/s^2")
let force = try abacus.evaluate("mass * accel")
print(force.display) // "784 N"
```

The static `Abacus.evaluate(_:)` / `eval(_:)` / `scalar(_:)` / `evaluateLenient(_:)` helpers use a
shared, read-only engine: assignments such as `"x = 5"` throw `AbacusError` with code
`.assignmentNotSupported`. Create an `Abacus` instance to define variables.

### Errors

Every throwing method throws `AbacusError`, which has a `code`, a `message`, the offending `detail`
(unit, function, token…), an optional `note`, and — when the engine knows it — where in the
expression the problem is:

```swift
let expr = "5 m + 3 s"
do {
    try abacus.eval(expr)
} catch let error as AbacusError {
    error.code              // .incompatibleDimensions
    error.note              // "m + s"
    error.range(in: expr)   // the "+" (Range<String.Index>); nsRange(in:) for NSAttributedString
}

// Or filter by code
do { try abacus.eval("foo + 1") } catch let error as AbacusError where error.code == .unknownUnit { /* ... */ }
```

### Compiled Expressions (Bytecode VM)

Compile an expression once and evaluate it repeatedly as variables change:

```swift
let abacus = Abacus()
try abacus.setVariable("x", value: 0)
let expr = try abacus.compile("x^2 + 2*x + 1")

for x in [1.0, 2.0, 3.0] {
    try abacus.setVariable("x", value: x)
    let y = try abacus.scalar(expr) // 4.0, 9.0, 16.0 (skips string formatting)
}
```

### Live-Typing, Formatting & Editor Helpers

```swift
let abacus = Abacus()
abacus.thousandsSeparator = true

// Lenient as-you-type evaluation
try abacus.evalLenient("what is 15% of $84?") // "$12.60"
try abacus.evalLenient("50 + 20 +")           // "70"
try abacus.evalLenient("sqrt(144")            // "12"
try abacus.evalLenient("tip = 15% of $84")    // "$12.60", and defines `tip`

// Compound unit breakdown & number bases
try abacus.evalCompound("5000 s", units: ["h", "min", "s"]) // "1 h 23 min 20 s"
try abacus.eval("255 in hex")                               // "0xff"

// Theme-agnostic highlighting & dimension-aware autocomplete (Abacus only, not AbacusLite)
let line = "20 °C + 5 µm"
for span in abacus.highlight(line) {
    let range = span.range(in: line)      // Range<String.Index>
    let nsRange = span.nsRange(in: line)  // NSRange, for NSAttributedString / NSTextStorage
}
let completions = abacus.completions(for: line, cursor: line.endIndex)
let replace = completions.replacementRange(in: line, cursor: line.endIndex)
```

Highlight spans, `CompletionResult.startByte` and `AbacusError.byteRange` are UTF-8 byte offsets.
Don't use them as `String` or `NSString` offsets directly — characters such as `°`, `µ`, `€` and
emoji take several bytes. Use the `range(in:)`, `nsRange(in:)` and `startIndex(in:)` helpers.

### Time Zones

`Abacus(timeZone:)`, `AbacusSession(timeZone:)` and `setDefaultTimezone(_: TimeZone?)` follow the
zone's daylight-saving rules, so a New York date in July shows EDT and one in January shows EST.
The engine has US/Canada, European, south-eastern Australian, New Zealand and Egyptian rules, and
matches a Foundation zone to one of them using the zone's transitions this year. Zones without
daylight saving are exact. Zones whose rules match none of the engine's (for example Chile,
Israel, Paraguay or Lord Howe Island) use the offset in effect when you set the zone, so they can
be an hour off for part of the year.

Rules are applied as they are today to every year, so dates before a region's current rules were
adopted may be an hour off.

String zones: city and IANA names (`"New York"`, `"Europe/Paris"`) follow daylight saving;
abbreviations (`"EST"`, `"CEST"`) and offsets (`"+05:30"`) are fixed.

Date results carry the resolved instant and timezone, so there is no display text to parse:

```swift
let abacus = Abacus(timeZone: .current)
let result = try abacus.evaluate("tomorrow at 9am")
result.date              // the instant, as a Foundation `Date`
result.timeZone          // fixed-offset `TimeZone` in effect at that instant
result.dateTimeZoneName  // "EDT", "CET", …
result.hasTime           // true; false for "tomorrow" on its own
```

`hasTime` is `true` when a time was written (`"tomorrow at noon"`, `"2026-07-01 00:00"`), for
`now`, and after arithmetic that moves a date off midnight. Dates without a timezone have a `nil`
`timeZone`, and their `date` reads the wall-clock time as UTC.

### Decimal Commas & Duration Input

Both are opt-in and available in `Abacus` and `AbacusLite`. By default `1.5` is a decimal and `m`
is metres.

```swift
let abacus = Abacus()
abacus.decimalSeparator = .comma
try abacus.eval("1,5 + 2,5")      // "4"
try abacus.eval("max(1,5; 2,5)")  // "2.5"

let timer = Abacus()
timer.durationInput = true
try timer.eval("1h 30m")          // "90 min"
try timer.eval("1h 30m in s")     // "5400 s"
```

With `.comma`, a `,` directly between two digits is always a decimal comma, so `max(1,2)` is
`max(1.2)`. Separate function and interval arguments with `;` (`max(1,5; 2,5)`) or with a comma
followed by a space (`max(1,5, 2,5)`). A `.` is only accepted in complete three-digit thousands
groups (`1.234,5`); any other `.` in a number (`1.5`) throws `.invalidNumber` rather than being
guessed. Results are still displayed with a `.` decimal point.

With `durationInput`, `m` means minutes everywhere in the expression, adjacent durations add in any
order (`30m 1h`), and a sum is shown in its smallest unit (`1h 30m 15s` is `5415 s`).

### Async / Concurrency

`Abacus` is thread-safe (`@unchecked Sendable`), backed by an internal read-write lock in Rust so concurrent read-only evaluations run in parallel.

For actor-isolated usage:

```swift
let session = AbacusSession(timeZone: .current)

Task {
    let speed = try await session.evaluate("100 km / 2 hours")
    print(speed.display) // "50 km/h"
}
```

### Live Exchange Rates

Fetch latest rates directly from Frankfurter API:

```swift
let abacus = Abacus()
try await abacus.syncCurrencyRates()
```

Or pass a custom Frankfurter-compatible rates JSON payload:

```swift
try abacus.updateExchangeRates(json: jsonString)
```

## Installation

Add the package dependency to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/dylnfraser/abacus-swift.git", from: "0.2.0")
]
```

Then choose the product that fits your app:

- **`Abacus`** — Full engine (units, scientific/humorous units, stats, distributions, hypothesis tests, linear regression, financial functions, intervals, significant figures, compiled bytecode VM, syntax highlighting & tab completion).
- **`AbacusLite`** — Lightweight size-optimised preset (`units`, `currencies`, `date` with city/IANA timezones, `number-scales`, number bases, compound units, lenient mode, compiled expressions) built with `opt-level = "z"`, `panic = "abort"`, and nightly `build-std` + `panic=immediate-abort` for launchers, widgets, and extensions.

```swift
// Full engine
.product(name: "Abacus", package: "abacus-swift")

// Lightweight lite preset (same `Abacus` / `AbacusSession` Swift API)
.product(name: "AbacusLite", package: "abacus-swift")
```

**Use one product per app or extension target, not both.** Both are static libraries containing the
Rust runtime (for example `_rust_eh_personality`), so linking both into one binary fails with
duplicate symbols, and both modules export the same Swift type names (`Abacus`, `AbacusSession`,
`CalculationResult`…). An app can use `Abacus` while its widget or extension uses `AbacusLite`.

Supports macOS 13+ and iOS 16+.

The package uses prebuilt universal static XCFrameworks (`arm64` + `x86_64` for macOS and iOS Simulator, `arm64` for iOS) generated via Mozilla UniFFI, so consumers do not need Rust installed. Releases download them from the GitHub release assets, verified by the checksums in `Package.swift`. To build them yourself, see Development.

### Crash Behaviour

The Rust engine is fuzzed, but if it hits an internal bug (a Rust panic):

- **`AbacusLite`** is built with `panic = "immediate-abort"` for size, so a panic **terminates the
  host process** immediately.
- **`Abacus`** turns a panic in a throwing call into a thrown error, but a panic inside a
  non-throwing call (a property getter or setter, `highlight`, `completions`, `removeVariable`…)
  crashes through the generated bindings' `try!`.

If you evaluate untrusted input in a process that must not crash, run it in a separate process
(an XPC service, for example).

## License

The Swift wrapper, the Rust FFI crate and the abacus engine are MIT — see [LICENSE](LICENSE). The
prebuilt XCFrameworks also contain third-party code under MIT, Apache-2.0 and MPL-2.0 (UniFFI); see
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

### Redistributing in an app

You may ship `Abacus` or `AbacusLite`, including the bundled XCFrameworks, in free or commercial
apps, extensions and widgets, closed source or open. To comply:

- Include the MIT notice from [LICENSE](LICENSE) and the notices in
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) somewhere users can read them (an
  acknowledgements or licenses screen, or a file shipped with the app).
- UniFFI's MPL-2.0 applies only to its own files, which this package doesn't modify. Its source is
  available upstream (linked in the notices), so you have nothing further to publish. If you modify
  UniFFI's files yourself, make those modified files available under the MPL-2.0.

Nothing else is required: there is no copyleft on your own code, and no attribution in the UI
beyond the notices.

## Development

Rebuilding the Rust bindings and XCFrameworks requires Rust and the Apple targets. `AbacusLite` is built with a pinned nightly (`nightly-2026-11-28`, set in `scripts/build-xcframework.sh`; override it with `ABACUS_NIGHTLY`), which the script installs if needed. Locally built frameworks in `Frameworks/` take precedence over the release downloads.

```bash
rustup target add aarch64-apple-darwin x86_64-apple-darwin aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios

# Build both Abacus.xcframework and AbacusLite.xcframework
./scripts/build-xcframework.sh

# Or build a single variant (and optionally optimize the full variant for size with --small)
./scripts/build-xcframework.sh --full
./scripts/build-xcframework.sh --full --small
./scripts/build-xcframework.sh --lite

swift test
```

### Releasing

Run the **Release** workflow (`.github/workflows/release.yml`) with a version such as `0.2.0`. It
builds both frameworks, runs the tests, uploads the zipped frameworks as release assets, writes
their checksums into `Package.swift` (via `scripts/package-release.sh`), and commits and tags that
change. Add the version's section to `CHANGELOG.md` first.
