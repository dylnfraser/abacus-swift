# Changelog

The Swift API (`Abacus`, `AbacusSession`, `CalculationResult`, `ResultKind`, `AbacusFfiError`) is unchanged in these releases. The values returned in `display`, `unit` and `scalarValue` changed for some expressions, as listed below.

## Unreleased

### Changed

- Products of units with the same dimension are merged into the first unit written: `3 km * 4 m` returns `unit` `"km^2"` and `scalarValue` `0.012` (previously `"km*m"` and `12`). Units in the denominator are merged the same way: `100 km/h / 5 s` returns `"72000 km/h^2"`.
- Integer powers of a unit render as plain exponents: `(5 m)^2` returns `unit` `"m^2"` (previously `"(m)^2"`).

### Not merged

- An explicit target unit is kept as written: `1 km * 1 m to km*m` returns `"1 km*m"`.
- Currencies are not merged, so the result doesn't change when exchange rates sync: `5 USD * 3 EUR` returns `"15 $*EUR"`.
- Business-day units (`bdays`, `workdays`) are not merged with calendar time units.
- Units whose scales differ by more than 10⁶ are not merged: `1 au * 1 cm` returns `"1 au*cm"`.

### Fixed

- Results whose units are all in the denominator no longer lose their unit: `2 / 1 km` returns `"2 1/km"` with `unit` `"1/km"` (previously `"2"` with `unit` `nil`).
- Merging units no longer adds floating-point noise: `2 ft * 6 in` returns `scalarValue` `1.0` (previously `0.9999999999999997`).
- The `abacus` dependency is pinned to an exact commit, and `scripts/build-xcframework.sh` builds with `--locked`.
