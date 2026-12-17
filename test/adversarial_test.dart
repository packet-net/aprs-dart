// Regression tests from the independent adversarial review: edge cases the conformance vectors do
// not pin, including Dart-specific numeric limits and performance.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aprs/aprs.dart';
import 'package:test/test.dart';

void main() {
  group('extreme numeric values', () {
    test('a frequency offset at the smallest signed 64-bit integer is out of range', () {
      final data = PositionReport(
        latitude: 51.5,
        longitude: -0.5,
        symbol: const AprsSymbol('/', '>'),
        frequency: VoiceFrequency(mhz: 146.52, offsetKhz: -9223372036854775808),
      );
      expect(
        () => encodeInformation(data),
        throwsA(isA<AprsEncodeError>().having((e) => e.code, 'code', 'value-out-of-range')),
      );
    });

    test('an overlong telemetry value does not decode to infinity', () {
      final line = 'N0CALL>APZ001:T#001,${'9' * 400},2,3,4,5,00000000';
      final packet = decodeTnc2(line);
      expect(packet.data, isA<Unrecognized>());
      expect(packet.diagnostics.map(formatDiagnostic), contains('error:invalid-telemetry'));
    });

    test('an overlong NMEA value is left out instead of becoming infinity', () {
      String checksum(String body) {
        var x = 0;
        for (final c in body.codeUnits) {
          x ^= c;
        }
        return x.toRadixString(16).toUpperCase().padLeft(2, '0');
      }

      final body = 'GPRMC,123519,A,4807.038,N,01131.000,E,${'9' * 400},022.4,084.4,230394,003.1,W';
      final sentence = '$body*${checksum(body)}';
      final packet = decodeTnc2('N0CALL>APZ001:\$$sentence');
      final data = packet.data as NmeaSentence;
      expect(data.sentence, sentence);
      expect(data.speedKnots, isNull);
      expect(data.courseDegrees, 22.4);
    });

    test('non-finite weather extra values are refused as not-a-number', () {
      final data = PositionReport(
        latitude: 51.5,
        longitude: -0.1,
        symbol: const AprsSymbol('/', '_'),
        weather: Weather(temperatureF: double.nan),
      );
      expect(
        () => encodeInformation(data),
        throwsA(isA<AprsEncodeError>().having((e) => e.code, 'code', 'not-a-number')),
      );
    });
  });

  group('identifyTocall returns independent, mutable results', () {
    test('mutating one DeviceInfo does not poison the cache', () {
      final first = identifyTocall('APDW18')!;
      first.model = 'MUTATED';
      final second = identifyTocall('APDW18')!;
      expect(second.model, 'DireWolf');
      final packet = decodeTnc2('N0CALL>APDW18:>hi');
      expect(packet.device?.model, 'DireWolf');
      expect(identical(first, second), isFalse);
    });

    test('features are a mutable list like the field type says', () {
      final features = identifyTocall('APKVPA')!.features!;
      features.add('extra');
      expect(features, contains('extra'));
      expect(identifyTocall('APKVPA')!.features, isNot(contains('extra')));
    });
  });

  group('KISS framing', () {
    test('rejects an interior unescaped FEND (two frames in one call)', () {
      final frame = Aprs.from('M0LTE').status('x').build().toKiss();
      final two = Uint8List.fromList([...frame, ...frame]);
      expect(
        () => decodeKiss(two),
        throwsA(isA<AprsHeaderError>().having((e) => e.diagnostics.last.code, 'code', 'not-aprs-frame')),
      );
    });

    test('rejects an invalid or trailing FESC escape', () {
      for (final bytes in [
        [0xc0, 0x00, 0xdb, 0x01, 0xc0],
        [0xc0, 0x00, 0xdb, 0xc0],
      ]) {
        expect(
          () => unwrapKiss(Uint8List.fromList(bytes)),
          throwsA(isA<AprsHeaderError>().having((e) => e.diagnostics.last.code, 'code', 'not-aprs-frame')),
        );
      }
    });
  });

  group('hostile data and performance', () {
    test('a deeply nested hand-built third-party chain is refused without recursing', () {
      AprsData data = StatusReport(text: 'hi');
      for (var i = 0; i < 10000; i++) {
        data = ThirdParty(AprsPacket(source: 'N0CALL', destination: 'APZ001', information: Uint8List(0), data: data));
      }
      expect(
        () => encodeInformation(data),
        throwsA(isA<AprsEncodeError>().having((e) => e.code, 'code', 'invalid-third-party-header')),
      );
    });

    test('encoding large weather extra lists stays linear', () {
      String code(AprsData data) {
        try {
          encodeInformation(data);
          return 'written';
        } on AprsEncodeError catch (e) {
          return e.code;
        }
      }

      PositionReport weather(List<ExtraWeatherField> extra) => PositionReport(
        latitude: 51.5,
        longitude: -0.1,
        symbol: const AprsSymbol('/', '_'),
        weather: Weather(temperatureF: 70, extra: extra),
      );
      final bad = weather(List.generate(200000, (_) => ExtraWeatherField(letter: 'c', value: '12')));
      final good = weather(List.generate(200000, (_) => ExtraWeatherField(letter: 'X', value: '12')));
      expect(code(bad), 'text-reads-as-field');
      expect(code(good), 'information-field-too-long');
      final sw = Stopwatch()..start();
      expect(code(good), 'information-field-too-long');
      sw.stop();
      expect(sw.elapsedMilliseconds, lessThan(5000));
    });
  });

  group('diagnostic and refusal code tables', () {
    test('code lists are unmodifiable', () {
      expect(() => diagnosticCodes[0] = 'x', throwsUnsupportedError);
      expect(() => refusalCodes[0] = 'x', throwsUnsupportedError);
    });

    test('codes match the vectors', () {
      final root = Directory.current.path;
      final vectors = jsonDecode(File('$root/vectors/codes.json').readAsStringSync()) as Map;
      final codes = (vectors['codes'] as List).cast<Map>();
      expect(diagnosticCodes.toSet(), codes.map((c) => c['id']).toSet());
      expect(diagnosticMeanings, {for (final c in codes) c['id'] as String: c['meaning'] as String});
      expect(tolerableCodes, {
        for (final c in codes)
          if (c['tolerable'] == true) c['id'] as String,
      });
      final refusals = (vectors['refusals'] as List).cast<Map>();
      expect(refusalMeanings, {for (final r in refusals) r['id'] as String: r['meaning'] as String});
    });
  });
}
