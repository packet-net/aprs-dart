// Decoded packets own their bytes; KISS and port errors; garbled timestamps; lifting never joins.

import 'dart:convert';
import 'dart:typed_data';

import 'package:aprs/aprs.dart';
import 'package:test/test.dart';

import 'package:aprs/src/bytes.dart' show decodeUtf8, encodeUtf8;

String _text(Uint8List b) => utf8.decode(b);

void main() {
  group('a decoded packet owns its bytes', () {
    final built = Aprs.from('M0LTE-9').status('hello').build();

    test('decodeAx25', () {
      final buf = Uint8List.fromList(built.toAx25());
      final p = decodeAx25(buf);
      buf.fillRange(0, buf.length, 0x41);
      expect(_text(p.information), '>hello');
      expect(p.data.type, 'status');
    });

    test('decodeKiss', () {
      final buf = Uint8List.fromList(built.toKiss());
      final p = decodeKiss(buf);
      buf.fillRange(0, buf.length, 0x41);
      expect(_text(p.information), '>hello');
    });

    test('unwrapKiss result is not the input', () {
      final buf = Uint8List.fromList(built.toKiss());
      final out = unwrapKiss(buf);
      final before = List<int>.from(out);
      buf.fillRange(0, buf.length, 0x41);
      expect(out.toList(), before);
    });

    test('decodeTnc2 from bytes', () {
      final buf = Uint8List.fromList(encodeUtf8('M0LTE>APZ001:>hello'));
      final p = decodeTnc2(buf);
      buf.fillRange(0, buf.length, 0x41);
      expect(_text(p.information), '>hello');
    });

    test('decodeInformation and a third-party inner packet', () {
      final buf = Uint8List.fromList(encodeUtf8('}M0LTE>APZ001,TCPIP*:>inner'));
      final r = decodeInformation(buf, 'APZ001');
      buf.fillRange(0, buf.length, 0x41);
      expect(r.data.type, 'third-party');
      expect(_text((r.data as ThirdParty).packet.information), '>inner');
      final outer = Uint8List.fromList(encodeUtf8('N0CALL>APZ001:}M0LTE>APZ001,TCPIP*:>inner'));
      final p = decodeTnc2(outer);
      outer.fillRange(0, outer.length, 0x41);
      expect(p.data.type, 'third-party');
      expect(_text((p.data as ThirdParty).packet.information), '>inner');
    });
  });

  group('decodeKiss on unusable frames', () {
    final cases = <String, List<int>>{
      'an empty frame': [0xc0, 0xc0],
      'no bytes': [],
      'a non-data command': [0xc0, 0x01, 0x20, 0xc0],
      'a command byte on another port with a command': [0xc0, 0x13, 0xc0],
    };
    for (final e in cases.entries) {
      test(e.key, () {
        for (final f in [
          () => decodeKiss(Uint8List.fromList(e.value)),
          () => unwrapKiss(Uint8List.fromList(e.value)),
        ]) {
          try {
            f();
            fail('not refused');
          } on AprsHeaderError catch (err) {
            expect(err.diagnostics.last.code, 'not-aprs-frame');
          }
        }
      });
    }
  });

  group('toKiss port', () {
    final b = Aprs.from('M0LTE-9').status('hi').build();
    test('accepts 0 to 15', () {
      for (var port = 0; port <= 15; port++) {
        expect(b.toKiss(port)[1], port << 4);
      }
      expect(wrapKiss(Uint8List(1), 15)[1], 0xf0);
    });
    test('refuses anything else', () {
      for (final port in [16, -1, 1.5, double.nan, double.infinity, 256]) {
        expect(() => b.toKiss(port), throwsRangeError);
        expect(() => wrapKiss(Uint8List(1), port), throwsRangeError);
      }
    });
  });

  group('garbled timestamp before an uncompressed position', () {
    const hdr = 'N0CALL>APZ001:';
    List<String> codes(String line, [ParseOptions? o]) =>
        decodeTnc2(line, o).diagnostics.map((d) => '${d.severity}:${d.code}').toList();
    num? lat(String line, [ParseOptions? o]) {
      final d = decodeTnc2(line, o).data;
      return d is PositionReport ? d.latitude : null;
    }

    test('reads after the seven bytes for every time indicator', () {
      for (final dti in ['@', '/']) {
        for (final c in ['z', '/', 'h']) {
          final line =
              '$hdr$dti'
              'R30549$c'
              '2831.07N/08142.92W_015/001g006t058';
          expect(lat(line), closeTo(28.5178333, 1e-6));
          expect(codes(line), ['warning:malformed-timestamp']);
        }
      }
    });

    test('is rejected by malformed-timestamp when strict', () {
      final line = '$hdr@R30549z2831.07N/08142.92W_015/001g006t058';
      final p = decodeTnc2(line, ParseOptions.strict);
      expect(hasErrors(p), isTrue);
      expect(p.diagnostics.first.code, 'malformed-timestamp');
    });

    test('re-encodes without a timestamp', () {
      final at = decodeTnc2('$hdr@R30549z2831.07N/08142.92W-');
      expect(decodeUtf8(encodeInformation(at.data).information), '=2831.07N/08142.92W-');
      final sl = decodeTnc2('$hdr/R30549z2831.07N/08142.92W-');
      expect(decodeUtf8(encodeInformation(sl.data).information), '!2831.07N/08142.92W-');
    });

    test('a seventh byte that is not a time indicator keeps the old reading', () {
      final line = '$hdr@R30549x2831.07N/08142.92W-';
      expect(lat(line), closeTo(54.06038968, 1e-6));
      expect(codes(line), ['warning:malformed-timestamp']);
    });

    test('a compressed position after the seven bytes does not win', () {
      final line = '$hdr@R30549z/5L!!<*e7>{?!';
      final a = decodeTnc2(line);
      expect(a.diagnostics.map((d) => d.code).toList(), ['malformed-timestamp']);
      final d = a.data;
      expect(d is PositionedData && d.compressed, isTrue);
    });

    test('a field shorter than nine bytes cannot take the branch', () {
      expect(() => decodeTnc2('$hdr@R30549z'), returnsNormally);
      expect(() => decodeTnc2('$hdr@R30549z2'), returnsNormally);
    });
  });

  group('number patterns keep their language', () {
    test('telemetry, coefficient and footprint decode as before', () {
      String tel(String v) => decodeTnc2('N0CALL>APZ001:T#001,$v,2,3,4,5,00000000').data.type;
      expect(tel('12.5'), 'telemetry');
      expect(tel('-.5'), 'telemetry');
      expect(tel('7.'), 'telemetry');
      expect(tel('1.2.3'), 'unrecognized');
      expect(tel('.'), 'unrecognized');
      String q(String v) => decodeTnc2('N0CALL>APZ001:?APRS? $v').data.type;
      expect(q('51.5,-1.2,0050'), 'query');
      expect(q('51.,1.,0050'), 'query');
      expect(q('.,1,0050'), 'unrecognized');
    });
  });
}
