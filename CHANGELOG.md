# Changelog

## 1.4.3

- Avoided 64-bit integer overflow in weather, snowfall, frequency, builder Celsius conversion, compressed speed, `phgValues` and read-back calculations, using JavaScript double arithmetic throughout.
- Hardened neutral-form parsing: missing required fields, missing nested numbers, list element types, third-party packet fields, boolean truthiness and JavaScript number syntax now match the reference behavior.
- `buildRecipe` validates malformed recipe arguments instead of throwing `TypeError`, and a recipe with no station defaults to `N0CALL`.
- `readsAsHeld` compares neutral data without JSON encoding, so non-finite held data refuses `not-encodable` rather than `malformed`.
- The dump tool reads deeply nested JSON and finds lost keys without recursion.
- `BuiltPacket` path entries cannot be mutated to change the header it writes.
- Added regression tests for the second adversarial review.

## 1.4.2

- Raised the minimum SDK to Dart 3.8, matching the lints and formatter configuration.
- Encoding large weather extra-field lists and decoding many extra weather fields now take linear time.
- `identifyTocall` returns independent `DeviceInfo` objects with mutable feature lists, so mutating one packet's device no longer affects later lookups.
- KISS framing rejects interior unescaped FEND delimiters and invalid or trailing FESC escapes.
- Overlong telemetry and NMEA numeric fields no longer decode to infinity; malformed telemetry is refused and unparseable NMEA values are left out.
- Narrowed the public exports, made the diagnostic and refusal code lists unmodifiable, and corrected README and CHANGELOG details.
- `scripts/generate_deviceid.py` now reproduces the checked-in file exactly.
- Added regression tests for these cases.

## 1.4.1

- A frequency offset at the smallest 64-bit integer boundary is refused `value-out-of-range`, as the other implementations do, rather than `value-has-no-form`; rounding helpers avoid 64-bit integer overflow on extreme values.

## 1.4.0

First Dart release, sharing its major and minor version with aprs-vectors 1.4.

- Decoding from TNC2 / APRS-IS text, AX.25 frames and KISS frames, every APRS 1.2 data type, with lenient, strict or per-code options.
- Encoding and the station builder, with read-back checks and the shared refusal codes.
- TNC2, AX.25 and KISS output, device identification from the APRS device identification database, and named symbols.
- `bin/aprs_dump.dart`, the dump tool for the vectors' `tools/compare.py`.
- Every case in aprs-vectors 1.4 passes.
