// The public API beyond the conformance vectors: the builder, symbols, options, AX.25 and KISS.

import 'dart:typed_data';

import 'package:aprs/aprs.dart';
import 'package:test/test.dart';

import 'package:aprs/src/bytes.dart' show bytesToHex, decodeUtf8;
import 'package:aprs/src/neutral.dart' show toNeutralData;

String _codeOf(void Function() fn) {
  try {
    fn();
  } on AprsEncodeError catch (e) {
    return e.code;
  }
  throw StateError('not refused');
}

void main() {
  group('builder', () {
    test('builds a position report', () {
      final packet = Aprs.from('M0LTE-9')
          .via(['WIDE1-1', 'WIDE2-1'])
          .position(51.45, -0.98)
          .symbol(Symbols.car)
          .courseDegrees(88)
          .speedKnots(36)
          .comment('Mobile')
          .build();
      expect(packet.toTnc2(), 'M0LTE-9>APZ001,WIDE1-1,WIDE2-1:!5127.00N/00058.80W>088/036Mobile');
      expect(packet.destination, 'APZ001');
      final back = decodeTnc2(packet.toTnc2());
      expect(back.data.type, 'position');
      expect(back.diagnostics, isEmpty);
    });

    test('builds a timestamped, messaging position with altitude and a frequency', () {
      final line = Aprs.from('M0LTE')
          .to('APZTS1')
          .position(49.05833333333333, -72.02916666666667)
          .symbol('/>')
          .timestamp(AprsTimestamp('dhm-zulu', day: 9, hour: 23, minute: 45))
          .messaging()
          .altitudeFeet(1234)
          .frequency(146.52, VoiceFrequency(mhz: 146.52, tone: 'tone', toneValue: 100))
          .comment('Hello')
          .toTnc2();
      expect(line, 'M0LTE>APZTS1:@092345z4903.50N/07201.75W>146.520MHz T100/A=001234 Hello');
    });

    test('builds a compressed position with an overlay', () {
      final packet = Aprs.from(
        'M0LTE',
      ).position(51.45, -0.98).symbol(withOverlay(Symbols.gateway, 'I')).compressed().comment('IGate').build();
      final back = decodeTnc2(packet.toTnc2());
      final d = back.data as PositionReport;
      expect(d.compressed, isTrue);
      expect(d.symbol, withOverlay(Symbols.gateway, 'I'));
      expect(d.comment, 'IGate');
    });

    test('builds a Mic-E report and computes its destination', () {
      final packet = Aprs.from('N0CALL')
          .micE(33.42733333333334, -112.129)
          .symbol(Symbols.jeep)
          .micEMessage('returning')
          .courseDegrees(251)
          .speedKnots(20)
          .build();
      expect(packet.destination, 'S32UVT');
      final back = decodeTnc2(packet.toTnc2());
      final d = back.data as MicEReport;
      expect(d.micEMessage, 'returning');
      expect(d.courseDegrees, 251);
      expect(d.speedKnots, 20);
    });

    test('builds an object, a killed item, a message, an ack, status, weather and telemetry', () {
      expect(
        Aprs.from('M0LTE')
            .object('LEADER', 49.05833333333333, -72.02916666666667)
            .timestamp(AprsTimestamp('dhm-zulu', day: 9, hour: 23, minute: 45))
            .symbol(Symbols.car)
            .courseDegrees(88)
            .speedKnots(36)
            .toTnc2(),
        'M0LTE>APZ001:;LEADER   *092345z4903.50N/07201.75W>088/036',
      );
      expect(
        Aprs.from('M0LTE').item('AID #2', 49.05833333333333, -72.02916666666667).symbol('/A').killed().toTnc2(),
        'M0LTE>APZ001:)AID #2_4903.50N/07201.75WA',
      );
      expect(
        Aprs.from('M0LTE').message('WU2Z', 'Testing').messageId('003').toTnc2(),
        'M0LTE>APZ001::WU2Z     :Testing{003',
      );
      expect(
        Aprs.from('M0LTE').message('WU2Z', 'Hello').messageId(12).replyAck('34').toTnc2(),
        'M0LTE>APZ001::WU2Z     :Hello{12}34',
      );
      expect(Aprs.from('M0LTE').ack('KB2ICI-14', '003').toTnc2(), 'M0LTE>APZ001::KB2ICI-14:ack003');
      expect(Aprs.from('M0LTE').reject('KB2ICI-14', '003').toTnc2(), 'M0LTE>APZ001::KB2ICI-14:rej003');
      expect(
        Aprs.from(
          'M0LTE',
        ).status('Net Control Center').timestamp(AprsTimestamp('dhm-zulu', day: 9, hour: 23, minute: 45)).toTnc2(),
        'M0LTE>APZ001:>092345zNet Control Center',
      );
      expect(
        Aprs.from('M0LTE').status('My house').locator('io91sx', Symbols.house).toTnc2(),
        'M0LTE>APZ001:>IO91SX/- My house',
      );
      expect(
        Aprs.from('M0LTE')
            .weatherAt(
              WeatherInput(windDirectionDegrees: 220, windSpeedMph: 4, windGustMph: 5, temperatureF: 77),
              49.05833333333333,
              -72.02916666666667,
            )
            .toTnc2(),
        'M0LTE>APZ001:!4903.50N/07201.75W_220/004g005t077',
      );
      expect(
        Aprs.from('M0LTE').telemetry(5, [199, 0, 255, 73, 123], '01101001').toTnc2(),
        'M0LTE>APZ001:T#005,199,000,255,073,123,01101001',
      );
      expect(
        Aprs.from('M0LTE').telemetryNames(['Battery', 'Temp']).toTnc2(),
        'M0LTE>APZ001::M0LTE    :PARM.Battery,Temp',
      );
      expect(Aprs.from('M0LTE').bulletin('1', 'Net tonight at 8').toTnc2(), 'M0LTE>APZ001::BLN1     :Net tonight at 8');
    });

    test('refuses what the spec does not allow', () {
      expect(_codeOf(() => Aprs.from('M0LTE').message('N0CALL', 'x' * 68).build()), 'too-long');
      expect(
        _codeOf(() => Aprs.from('M0LTE').position(51, 0).symbol('/>').comment('/A=001234').build()),
        'text-reads-as-field',
      );
      expect(
        _codeOf(
          () => Aprs.from('M0LTE')
              .object('OR4F ', 51, 2)
              .symbol('/>')
              .timestamp(AprsTimestamp('dhm-zulu', day: 1, hour: 2, minute: 3))
              .build(),
        ),
        'padding-space',
      );
      expect(_codeOf(() => Aprs.from('M0LTE').position(91, 0).symbol('/>').build()), 'value-out-of-range');
    });

    test('writes AX.25 and KISS frames', () {
      final packet = Aprs.from('M0LTE-9').via(['WIDE2-1']).status('hello').build();
      final frame = packet.toAx25();
      expect(bytesToHex(frame), '82A0B4606062E09A6098A88A4072AE92888A64406303F03E68656C6C6F');
      expect((decodeAx25(frame).data as StatusReport).text, 'hello');
      expect(decodeKiss(packet.toKiss()).source, 'M0LTE-9');
      expect(bytesToHex(wrapKiss(Uint8List.fromList([0xc0, 0xdb]))), 'C000DBDCDBDDC0');
    });
  });

  group('symbols', () {
    test('names every symbol', () {
      expect(Symbols.car, const AprsSymbol('/', '>'));
      expect(symbolName(symbolOf('/_')), 'weatherStation');
      expect(describeSymbol(Symbols.car), 'Car');
      expect(Symbols.all.length, greaterThan(160));
    });

    test('puts overlays on alternate-table symbols that take one', () {
      final igate = withOverlay(Symbols.gateway, 'I');
      expect(igate, const AprsSymbol('I', '&'));
      expect(overlayOf(igate), 'I');
      expect(withoutOverlay(igate), Symbols.gateway);
      expect(acceptsOverlay(igate), isTrue);
      expect(describeSymbol(igate), describeSymbol(Symbols.gateway));
      expect(() => withOverlay(Symbols.car, '3'), throwsRangeError);
      expect(() => withOverlay(Symbols.gateway, 'i'), throwsRangeError);
    });
  });

  group('options and diagnostics', () {
    test('tolerates each tolerable code on its own', () {
      const line = 'N1EOE>APN391:!4216.95n/07243.20w#';
      expect(decodeTnc2(line).diagnostics.map(formatDiagnostic).toList(), [
        'warning:lowercase-hemisphere',
        'warning:lowercase-hemisphere',
      ]);
      expect(decodeTnc2(line, ParseOptions.strict).data.type, 'unrecognized');
      expect(decodeTnc2(line, ParseOptions.strict.withCode('lowercase-hemisphere')).data.type, 'position');
      expect(decodeTnc2(line, ParseOptions.lenient.without('lowercase-hemisphere')).data.type, 'unrecognized');
      expect(tolerableCodes.every(isTolerable), isTrue);
      expect(() => ParseOptions.lenient.withCode('truncated'), throwsRangeError);
    });

    test('throws for an unusable header', () {
      expect(() => decodeTnc2('no header at all'), throwsA(isA<AprsHeaderError>()));
      try {
        decodeTnc2('N0 CALL>APZ001:>hi');
        fail('not refused');
      } on AprsHeaderError catch (e) {
        expect(e.diagnostics.map(formatDiagnostic).toList(), ['error:invalid-address']);
      }
    });

    test('identifies devices', () {
      expect(identifyTocall('APDW18')?.model, 'DireWolf');
      final p = decodeTnc2('N1JCM-9>TRQP7T:`c\'wl|+>/`"4-}_%');
      expect(p.device?.vendor, 'Yaesu');
      expect(p.device?.model, 'FTM-400DR');
    });

    test('keeps the hemisphere of a zero coordinate', () {
      final packet = decodeTnc2('N0CALL>APZ001:!0000.00N\\00000.00W.');
      final d = packet.data as PositionReport;
      expect(d.longitude, -0.0);
      expect((1 / d.longitude), double.negativeInfinity);
      expect(decodeUtf8(encodeInformation(packet.data).information), '!0000.00N\\00000.00W.');
      expect(toNeutralData(packet.data)['longitude'], -0.0);
    });

    test('reads a q-construct only in the outer header, not in a third-party packet', () {
      final packet = decodeTnc2('N0CALL>APZ001:}N1CALL>APZ001,WIDE2-1,qAR,N2CALL:>hello');
      expect(packet.qConstruct, isNull);
      final data = packet.data as ThirdParty;
      expect(data.packet.qConstruct, isNull);
      expect(data.packet.path.map((e) => e.address).toList(), ['WIDE2-1', 'qAR', 'N2CALL']);
    });

    test('round-trips a frame through the encoder', () {
      final frame = encodeAx25(
        PacketToEncode(
          source: 'M0LTE',
          path: ['WIDE1-1'],
          data: StatusReport(text: 'x'),
        ),
      );
      expect(decodeAx25(frame).path.single.address, 'WIDE1-1');
      expect(decodeAx25(frame).path.single.used, isFalse);
    });
  });

  group('raw NMEA', () {
    const rmc = 'GPRMC,204717,A,3242.4549,N,08527.2835,W,000,340,090207,,*0C';
    test('reads the text after the checksum as a comment, and writes it back', () {
      final packet = decodeTnc2('WB4BYQ-3>APT311:\$$rmc/Home Station by TinyTrack');
      final d = packet.data as NmeaSentence;
      expect(d.sentence, rmc);
      expect(d.hasChecksum, isTrue);
      expect(d.comment, '/Home Station by TinyTrack');
      expect(decodeUtf8(encodeInformation(packet.data).information), '\$$rmc/Home Station by TinyTrack');
    });

    test('refuses a comment with no checksum to end the sentence, and fields the sentence does not say', () {
      expect(
        _codeOf(
          () => encodeInformation(NmeaSentence(sentence: 'GPGLL,2554.459,N,08020.187,W,154027.281,A', comment: 'x')),
        ),
        'invalid-nmea',
      );
      expect(
        _codeOf(
          () => encodeInformation(NmeaSentence(sentence: rmc, hasChecksum: true, latitude: 10, longitude: -85.454725)),
        ),
        'invalid-nmea',
      );
    });
  });
}
