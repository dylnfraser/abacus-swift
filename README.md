# abacus-swift

Swift bindings for [`abacus`](https://github.com/dylnfraser/abacus), a unit-aware math engine and interval calculator written in Rust.

Supports dimensional analysis, physical unit reduction, interval arithmetic, currency conversions, dates and city/IANA timezones, number bases, compiled bytecode expressions, lenient live-typing evaluation, and syntax highlighting / autocomplete, with Swift concurrency support (`Sendable` / `actor`).

## Usage

```swift
import Abacus

// Lock-free one-shot evaluation (no instance allocation)
let quick = try Abacus.eval("10 N * 5 m") // "50 J"

// Stateful engine instance (defaults to UTC for dates; pass `timeZone: .current` for local time)
let abacus = Abacus(timeZone: .current)

// Unit reduction and dimensional arithmetic
let res = try abacus.evaluate("10 N * 5 m")
print(res.display)     // "50 J"
print(res.scalarValue) // Optional(50.0)
print(res.unit)        // Optional("J")

// Intervals
let interval = try abacus.evaluate("[1 m, 2 m] + 50 cm")
print(interval.display) // "[1.5 m, 2.5 m]"

// Currency
let eur = try abacus.evaluate("$100 in EUR")
print(eur.display)

// Variable bindings
try abacus.evaluate("mass = 80 kg")
try abacus.evaluate("accel = 9.8 m/s^2")
let force = try abacus.evaluate("mass * accel")
print(force.display) // "784 N"
```

### Compiled Expressions (Bytecode VM)

Compile an expression once and evaluate it repeatedly as variables change:

```swift
let abacus = Abacus()
abacus.setVariable("x", value: 0)
let expr = try abacus.compile("x^2 + 2*x + 1")

for x in [1.0, 2.0, 3.0] {
    abacus.setVariable("x", value: x)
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

// Compound unit breakdown & number bases
try abacus.evalCompound("5000 s", units: ["h", "min", "s"]) // "1 h 23 min 20 s"
try abacus.eval("255 in hex")                               // "0xff"

// Theme-agnostic highlighting & dimension-aware autocomplete
let spans = abacus.highlight("10 km in m")
let line = "10 km in m"
let completions = abacus.completions(for: line, cursor: line.endIndex)
```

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

Supports macOS 13+ and iOS 16+.

The package includes prebuilt universal static XCFrameworks (`arm64` + `x86_64` for macOS and iOS Simulator, `arm64` for iOS) generated via Mozilla UniFFI, so consumers do not need Rust installed.

## Development

Rebuilding the Rust bindings and XCFrameworks requires Rust and the Apple targets (plus `nightly` with `rust-src` for `AbacusLite`):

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
