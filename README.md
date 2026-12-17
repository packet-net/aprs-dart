# aprs

An APRS (Automatic Packet Reporting System) encoder and decoder for Dart and Flutter.

- Decodes TNC2 / APRS-IS lines, AX.25 frames and KISS frames into a typed data model, with every defect it noticed reported as a diagnostic.
- Every APRS 1.2 data type: positions (plain, compressed, Mic-E), objects and items, weather, telemetry, messages and acks, bulletins, status, queries, capabilities, third-party traffic, NMEA, raw weather, user-defined data and the rest.
- Strict and lenient decoding, with each tolerated defect switchable on or off by itself.
- An encoder for every type that writes only what the spec allows, and refuses anything else with a shared refusal code.
- A fluent builder for the packets an application usually sends.
- Every APRS symbol by name, with overlays; device identification from the APRS device identification database.
- Pure Dart, no runtime dependencies. Bytes are `Uint8List`.

Conforms to [aprs-vectors](https://github.com/packet-net/aprs-vectors) 1.4: every case passes. It is conformance tested against the vectors shared with [aprs-cs](https://github.com/packet-net/aprs-cs) (C#), [aprs-rs](https://github.com/packet-net/aprs-rs) (Rust), [aprs-py](https://github.com/packet-net/aprs-py) (Python), [aprs-ts](https://github.com/packet-net/aprs-ts) (TypeScript), [aprs-c](https://github.com/packet-net/aprs-c) (C) and [aprs-go](https://github.com/packet-net/aprs-go) (Go).

## Install

Dart 3.8 or later.

```sh
dart pub add aprs
```

```dart
import 'package:aprs/aprs.dart';
```

## Decoding

```dart
import 'package:aprs/aprs.dart';

void main() {
  final packet = decodeTnc2(
    'M0LTE-9>APDR16,WIDE1-1,qAR,G4ABC-10:=5127.00N/00058.80W>088/036/A=000100 Mobile',
  );
  print(packet.source); // M0LTE-9
  print(packet.qConstruct?.station); // G4ABC-10
  print(packet.device?.model); // APRSdroid
  final data = packet.data;
  if (data is PositionReport) {
    print(data.latitude); // 51.45
    print(data.courseDegrees); // 88
    print(data.altitudeFeet); // 100
    print(data.comment); // Mobile
  }
}
```

`packet.data` is one Dart class per APRS data type, all extending `AprsData`: `PositionReport`, `MicEReport`, `ObjectReport`, `ItemReport`, `Message`, `Ack`, `Reject`, `Bulletin`, `NwsBulletin`, `TelemetryNames`, `TelemetryUnits`, `TelemetryCoefficients`, `TelemetryBits`, `DirectedQuery`, `StatusReport`, `TelemetryReport`, `WeatherReport`, `RawWeather`, `NmeaSentence`, `MaidenheadBeacon`, `Query`, `Capabilities`, `ThirdParty`, `UserDefined`, `TestData`, `AgreloDf` and `Unrecognized`. Quantities keep the units APRS sends them in, with the unit in the field name (`speedKnots`, `altitudeFeet`, `temperatureF`).

A Mic-E report carries half its position in the destination address; the decoder reads both.

```dart
final micE = decodeTnc2('N0CALL>S32UVT:`(_fn"Oj/');
if (micE.data is MicEReport) {
  final report = micE.data as MicEReport;
  print(report.micEMessage); // returning
  print(report.longitude); // -112.129
  print(report.speedKnots); // 20
}
```

`decodeAx25` decodes an AX.25 frame without flags or FCS, and `decodeKiss` a frame straight from a KISS TNC. `decodeTnc2` accepts a `String` (taken as UTF-8) or the received bytes as `Uint8List`.

## Diagnostics, strict and lenient

Real packets are often not quite right. The decoder reports everything it noticed, each with a severity and a code from the vectors' [codes.json](https://github.com/packet-net/aprs-vectors/blob/main/codes.json). By default it is lenient: a defect a receiver can safely work around is a warning, and the packet still decodes. A strict decoder rejects it instead, and the data is `Unrecognized`.

```dart
const line = 'N1EOE>APN391:!4216.95n/07243.20w#';

final lenient = decodeTnc2(line);
print(lenient.data.type); // position
print(lenient.diagnostics.map(formatDiagnostic).join(' ')); // warning:lowercase-hemisphere warning:lowercase-hemisphere

final strict = decodeTnc2(line, ParseOptions.strict);
print(strict.data.type); // unrecognized

final almostStrict = decodeTnc2(line, ParseOptions.strict.withCode('lowercase-hemisphere'));
print(almostStrict.data.type); // position
```

`ParseOptions.lenient.without('lowercase-hemisphere')` tolerates everything but one code. A header that cannot be used at all throws `AprsHeaderError`, whose `diagnostics` say why.

## Building packets

`Aprs.from(...)` starts a packet; pick what it is, set what you need, and `build()` encodes it.

```dart
import 'package:aprs/aprs.dart';

final packet = Aprs.from('M0LTE-9')
    .via(['WIDE1-1', 'WIDE2-1'])
    .position(51.45, -0.98)
    .symbol(Symbols.car)
    .courseDegrees(88)
    .speedKnots(36)
    .comment('Mobile')
    .build();

print(packet.toTnc2()); // M0LTE-9>APZ001,WIDE1-1,WIDE2-1:!5127.00N/00058.80W>088/036Mobile
final frame = packet.toAx25(); // or packet.toKiss() for a KISS TNC
```

The destination defaults to `APZ001` in the experimental range; give your application's own with `.to(...)`. The builder covers what an application usually sends:

```dart
final station = Aprs.from('M0LTE');

print(station.message('G4ABC', 'Meet at the club at 8?').messageId(42).toTnc2()); // M0LTE>APZ001::G4ABC    :Meet at the club at 8?{42
print(station.ack('G4ABC', '7').toTnc2()); // M0LTE>APZ001::G4ABC    :ack7
print(station.status('On the air').locator('IO91SX', Symbols.house).toTnc2()); // M0LTE>APZ001:>IO91SX/- On the air

print(
  station
      .object('NET', 51.5, -0.1)
      .timestamp(AprsTimestamp('dhm-zulu', day: 26, hour: 19, minute: 30))
      .symbol(Symbols.redCross)
      .comment('Net control')
      .toTnc2(),
); // M0LTE>APZ001:;NET      *261930z5130.00N/00006.00W+Net control

print(
  station
      .weatherAt(
        WeatherInput(
          windDirectionDegrees: 220,
          windSpeedMph: 4,
          windGustMph: 5,
          temperatureF: 61,
          humidityPercent: 80,
          pressureMbar: 1013.2,
        ),
        51.45,
        -0.98,
      )
      .toTnc2(),
); // M0LTE>APZ001:!5127.00N/00058.80W_220/004g005t061h80b10132

print(station.telemetryNames(['Battery', 'Temp']).toTnc2()); // M0LTE>APZ001::M0LTE    :PARM.Battery,Temp
print(station.telemetry(5, [199, 0, 255, 73, 123], '01101001').toTnc2()); // M0LTE>APZ001:T#005,199,000,255,073,123,01101001
```

The builder takes values as an application has them: a course of 0 is the spec's unknown course (360 is north), so it is `000` in an uncompressed report, no course in Mic-E, and refused in a compressed report. `speedKmh`, `altitudeM`, `temperatureC` and `rain1hMm` take metric values beside the APRS units; a builder setter replaces its quantity whatever unit it was given in. Values are rounded once, to the nearest step the field holds.

The builder writes nothing you did not ask for, and never reads the clock. Left unset: messaging is off (`!`, or `/` with a timestamp, and the Mic-E type code `'`), the Mic-E message is off duty, there is no path, the destination is `APZ001` (Mic-E computes its own), and there is no ambiguity, compression, message ID, reply-ack or bulletin group. An object or a positionless weather report needs a timestamp and is refused as `missing-field` without one. A position, object, item or Mic-E report needs a symbol and is refused as `invalid-symbol` without one; a weather report's symbol is `/_`. Telemetry analog values left out are five empty channels and bits left out are `00000000`; a sequence left out is `missing-field`.

Anything the spec does not allow is refused when you build it, with an `AprsEncodeError` saying why and carrying a shared refusal code. Every write ends with a read-back: the encoder decodes the information field it wrote and compares it with the data it was given, so it never returns bytes that read back as something else.

```dart
try {
  Aprs.from('M0LTE').position(51.45, -0.98).symbol('/>').comment('at /A=001234').build();
} on AprsEncodeError catch (e) {
  print(e.code); // text-reads-as-field
}
```

The encoder also works on data directly: `encodeInformation(data)` returns the information field bytes (and for Mic-E the destination), and `encodeTnc2` / `encodeAx25` a whole packet. `encodeTnc2` takes a `PacketToEncode`:

```dart
final encoded = encodeInformation(Message(addressee: 'G3NRW', text: 'Hi Ian', messageId: '01'));
print(String.fromCharCodes(encoded.information)); // :G3NRW    :Hi Ian{01
```

### Why a refusal

An `AprsEncodeError` carries a `code`, one of a short list of reasons (`refusalMeanings[code]` says what each means), shared with the other implementations. New codes may be added in later 1.x releases, so handle one you do not know. `does-not-read-back` is the fallback for a failed read-back check that no named rule explains.

## Writing out a received packet

A decoded packet keeps the information field as received. `packetToTnc2(packet)` and `packetToTnc2Bytes(packet)` give the TNC2 line, and `packetToAx25(packet)` the AX.25 UI frame. `packetToTnc2` returns text, so for a leniently decoded packet whose information field is not valid UTF-8 it refuses `tnc2-cannot-carry`; use `packetToTnc2Bytes` for those. These pass the information field through as it stands and are not encoders, so they make no size check; the header they write is judged and read back like any other. `hasErrors` and `hasWarnings` summarise the diagnostics, and `phgValues` turns a PHG's codes into watts, feet, dB and degrees.

```dart
final packet = decodeTnc2('N1EOE>APN391,N1NCI-3*,WIDE2-1:!4216.95N/07243.20W#PHG6230 Easthampton MA');
print(packetToTnc2(packet)); // N1EOE>APN391,N1NCI-3*,WIDE2-1:!4216.95N/07243.20W#PHG6230 Easthampton MA
print(hasWarnings(packet)); // false
if (packet.data is PositionReport) {
  final position = packet.data as PositionReport;
  if (position.phg != null) print(phgValues(position.phg!).powerWatts); // 36
}
```

## Symbols and device identification

Every symbol the APRS symbol tables define is available by name, with its description. Alternate-table symbols that the tables mark as taking an overlay can carry an overlay character.

```dart
print(Symbols.car); // />
print(describeSymbol(Symbols.digipeater)); // Digi (green star with white center)
final igate = withOverlay(Symbols.gateway, 'I');
print(igate); // I&
print(symbolName(igate)); // gateway
```

`packet.device` identifies the sending device or software from the [APRS device identification database](https://github.com/aprsorg/aprs-deviceid): by the destination address, or for a Mic-E report by its type code and suffix. `identifyTocall` looks one up directly.

## Conformance

The conformance vectors are a git submodule at `vectors/`. The test suite runs every case with every check the vectors' README defines (the lenient result, the strict result, the single-tolerance check, pass-through writers, re-encoding, encode cases and builder cases), one test per check per case, and every case passes.

`bin/aprs_dump.dart` is the dump tool for the vectors' `tools/compare.py`, in decode, encode and build modes:

```sh
git submodule update --init
dart pub get
dart run bin/aprs_dump.dart lines.hex.gz dart.jsonl.gz
dart run bin/aprs_dump.dart --encode data.jsonl.gz dart-encode.jsonl.gz
dart run bin/aprs_dump.dart --build recipes.jsonl.gz dart-build.jsonl.gz
python3 vectors/tools/compare.py dart.jsonl.gz other.jsonl.gz --names Dart Other --input lines.hex.gz
```

## Licence

MIT; see [LICENSE](LICENSE). The device identification data is from the APRS device identification database, CC BY-SA 2.0; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
