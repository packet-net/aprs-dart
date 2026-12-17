// Regression tests from the second independent adversarial review: 64-bit overflow in numeric
// fields, neutral-form malformed shapes, recipe validation, and tool stack safety.

import 'dart:convert';

import 'package:aprs/aprs.dart';
import 'package:aprs/src/bytes.dart' show encodeUtf8;
import 'package:aprs/src/neutral.dart' show fromNeutralData;
import 'package:aprs/src/recipe.dart' show buildRecipe;
import 'package:test/test.dart';

import '../bin/aprs_dump.dart' show encodeRecord, parseJson;

Map<String, dynamic> _m(Object? v) => (v as Map).cast<String, dynamic>();

String _codeOf(void Function() f) {
  try {
    f();
    return 'written';
  } on AprsEncodeError catch (e) {
    return e.code;
  }
}

void main() {
  group('64-bit integer boundaries are handled as JavaScript doubles', () {
    const big = 4611686018427387904; // 2^62
    test('weather rain and snowfall', () {
      for (final w in [
        WeatherInput(temperatureF: 50, windGustMph: 10, snow24hIn: big),
        WeatherInput(temperatureF: 50, windGustMph: 10, rain1hIn: big),
        WeatherInput(temperatureF: 50, windGustMph: 10, pressureMbar: 5534023222112866498),
      ]) {
        expect(
          _codeOf(() => Aprs.from('N0CALL').position(51, -1).symbol('/_').weather(w).toTnc2()),
          'value-out-of-range',
        );
      }
    });

    test('frequency MHz product', () {
      expect(
        _codeOf(() => Aprs.from('N0CALL').position(51, -1).symbol('/>').frequency(553402322211286694).toTnc2()),
        'value-has-no-form',
      );
    });

    test('builder Celsius conversion', () {
      expect(
        _codeOf(
          () => Aprs.from(
            'N0CALL',
          ).weather(WeatherInput(temperatureC: -8198552921648689607), at: DateTime.utc(2026, 1, 1)).toTnc2(),
        ),
        'value-out-of-range',
      );
    });

    test('compressed speed', () {
      expect(
        _codeOf(
          () => Aprs.from(
            'N0CALL',
          ).position(51, -1).symbol('//').compressed().courseDegrees(90).speedKnots(9223372036854775807).build(),
        ),
        'value-out-of-range',
      );
    });

    test('phgValues does not overflow', () {
      final v = phgValues(Phg(power: 9223372036854775807, height: 2, gain: 3, directivity: 9223372036854775807));
      expect(v.powerWatts, closeTo(8.507059173023462e+37, 1e30));
      expect(v.directivityDegrees, closeTo(4.150517416584649e+20, 1e15));
    });
  });

  group('neutral form validation', () {
    test('missing required numbers are missing-field', () {
      for (final data in [
        {'type': 'position', 'longitude': -0.1, 'symbol': '/>'},
        {'type': 'agrelo-df', 'quality': 5},
        {'type': 'agrelo-df', 'bearing_degrees': 90},
        {},
        {'type': null},
      ]) {
        expect(_codeOf(() => encodeInformation(fromNeutralData(_m(data)))), 'missing-field');
      }
    });

    test('missing nested numbers are not-a-number', () {
      for (final data in [
        {'type': 'position', 'latitude': 51.5, 'longitude': -0.1, 'symbol': '/>', 'phg': {}},
        {'type': 'position', 'latitude': 51.5, 'longitude': -0.1, 'symbol': '/>', 'dfs': {}},
        {'type': 'position', 'latitude': 51.5, 'longitude': -0.1, 'symbol': '/>', 'df_bearing': {}},
        {
          'type': 'position',
          'latitude': 51.5,
          'longitude': -0.1,
          'symbol': '\\l',
          'area': {'shape': 'line-down-right', 'color': 'red'},
        },
        {
          'type': 'position',
          'latitude': 51.5,
          'longitude': -0.1,
          'symbol': '/>',
          'telemetry': {
            'analog': [1, 2, 3],
          },
        },
        {'type': 'position', 'latitude': 51.5, 'longitude': -0.1, 'symbol': '/>', 'frequency': {}},
        {'type': 'query', 'query_type': 'APRS', 'footprint': {}},
        {'type': 'query', 'query_type': 'APRS', 'footprint': 'x'},
      ]) {
        expect(_codeOf(() => encodeInformation(fromNeutralData(_m(data)))), 'not-a-number');
      }
    });

    test('malformed lists and packet fields are refused', () {
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'mic-e',
                'latitude': 51.5,
                'longitude': -0.1,
                'symbol': '/>',
                'mic_e_message': 'off-duty',
                'legacy_telemetry': [null, '1', 3, 4, 5],
              }),
            ),
          ),
        ),
        'value-out-of-range',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'telemetry-names',
                'addressee': 'N0CALL',
                'names': [123],
              }),
            ),
          ),
        ),
        'malformed',
      );
      expect(
        _codeOf(
          () =>
              encodeInformation(fromNeutralData(_m({'type': 'telemetry-names', 'addressee': 'N0CALL', 'names': 'x'}))),
        ),
        'malformed',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'telemetry-coefficients',
                'addressee': 'N0CALL',
                'coefficients': ['x', 1, 0],
              }),
            ),
          ),
        ),
        'not-a-number',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(_m({'type': 'telemetry-coefficients', 'addressee': 'N0CALL', 'coefficients': 'x'})),
          ),
        ),
        'malformed',
      );
      expect(
        _codeOf(() => encodeInformation(fromNeutralData(_m({'type': 'capabilities', 'capabilities': 'x'})))),
        'malformed',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'capabilities',
                'capabilities': [
                  [5],
                ],
              }),
            ),
          ),
        ),
        'text-reads-as-field',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'weather',
                'timestamp': '01020304',
                'weather': {
                  'temperatureF': 50,
                  'extra': [{}],
                },
              }),
            ),
          ),
        ),
        'malformed',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'third-party',
                'packet': {
                  'source': 123,
                  'destination': 'APRS',
                  'path': [],
                  'data': {'type': 'status', 'text': 'x'},
                },
              }),
            ),
          ),
        ),
        'malformed',
      );
      expect(
        _codeOf(
          () => encodeInformation(
            fromNeutralData(
              _m({
                'type': 'third-party',
                'packet': {
                  'source': 'A',
                  'destination': 'APRS',
                  'path': [null],
                  'data': {'type': 'status', 'text': 'x'},
                },
              }),
            ),
          ),
        ),
        'malformed',
      );
    });

    test('JavaScript truthiness applies to neutral boolean flags', () {
      final data = fromNeutralData(
        _m({
          'type': 'position',
          'latitude': 51.5,
          'longitude': -0.1,
          'symbol': '/>',
          'compressed': 1,
          'course_degrees': 88,
          'speed_knots': 36,
        }),
      );
      final encoded = encodeInformation(data);
      expect(encoded.information[0], 0x21); // ! data type identifier
      final decoded = decodeInformation(encoded.information, 'APZ001');
      expect((decoded.data as PositionReport).compressed, isTrue);
    });
  });

  test('readsAsHeld refuses non-finite held data as not-encodable', () {
    final p = decodeTnc2('N0CALL>APZ001:!4903.50N/07201.75W>');
    final held = AprsPacket(
      source: p.source,
      destination: p.destination,
      path: p.path,
      information: p.information,
      diagnostics: p.diagnostics,
      data: PositionReport(
        latitude: double.infinity,
        longitude: -72.02916666666667,
        symbol: const AprsSymbol('/', '>'),
      ),
    );
    expect(
      () => packetToTnc2Bytes(held),
      throwsA(isA<AprsEncodeError>().having((e) => e.code, 'code', 'not-encodable')),
    );
  });

  group('buildRecipe malformed recipes refuse rather than throw', () {
    Map<String, dynamic> recipe(String report, Map<String, dynamic> args, {Map<String, dynamic>? station}) => {
      'station': station ?? {'source': 'N0CALL'},
      'report': report,
      'args': args,
    };

    test('invalid numeric and text argument types', () {
      expect(buildRecipe(0, recipe('weather', {'latitude': 51.5, 'temperature_f': 50})).refusal, 'missing-field');
      expect(
        buildRecipe(
          0,
          recipe('telemetry', {
            'sequence': '5',
            'analog': [1, 2, 3, 4, 5],
          }),
        ).refusal,
        'not-a-number',
      );
      expect(
        buildRecipe(0, recipe('position', {'latitude': '51.5', 'longitude': -0.1, 'symbol': '/>'})).refusal,
        'not-a-number',
      );
      expect(
        buildRecipe(
          0,
          recipe('position', {
            'latitude': 51.5,
            'longitude': -0.1,
            'symbol': '/>',
            'phg': {'power': '4'},
          }),
        ).refusal,
        'not-a-number',
      );
      expect(
        buildRecipe(
          0,
          recipe('weather', {
            'timestamp': {'utc': '2026-01-01T00:00:00Z', 'format': 'mdhm'},
            'temperature_f': 'x',
          }),
        ).refusal,
        'not-a-number',
      );
      expect(buildRecipe(0, recipe('message', {'addressee': 'N0CALL', 'text': 123})).refusal, 'malformed');
      expect(
        buildRecipe(
          0,
          recipe('position', {'latitude': 51.5, 'longitude': -0.1, 'symbol': '/>', 'comment': 123}),
        ).refusal,
        'text-reads-as-field',
      );
      expect(
        buildRecipe(
          0,
          recipe('position', {'latitude': 51.5, 'longitude': -0.1, 'symbol': '/>', 'timestamp': null}),
        ).result,
        'unsupported',
      );
      expect(
        buildRecipe(
          0,
          recipe('position', {
            'latitude': 51.5,
            'longitude': -0.1,
            'symbol': '/>',
            'speed_knots': 10,
            'speed_kmh': null,
          }),
        ).refusal,
        'value-given-twice',
      );
    });

    test('a recipe with no station defaults to N0CALL', () {
      final r = buildRecipe(0, {
        'report': 'status',
        'args': {'text': 'hi'},
      }, 'tnc2');
      expect(r.result, 'built');
      expect(utf8.decode(r.bytes!), 'N0CALL>APZ001:>hi');
    });
  });

  group('JavaScript number parsing and immutability', () {
    test('0b and 0o prefixes in Mic-E SSID and telemetry text', () {
      final r = decodeInformation(encodeUtf8('`(_fn"Oj/'), 'S32UVT-0b10');
      expect((r.data as MicEReport).destinationSsid, 2);
      expect(
        _codeOf(
          () => encodeInformation(
            TelemetryCoefficients(addressee: 'N0CALL', coefficients: [2], coefficientsText: ['0b10']),
          ),
        ),
        'text-reads-as-field',
      );
    });

    test('BuiltPacket path entries cannot be mutated into writing another header', () {
      final p = Aprs.from('N0CALL').via(['WIDE1-1']).status('hi').build();
      p.path[0].address = 'BAD BAD';
      expect(p.toTnc2(), 'N0CALL>APZ001,WIDE1-1:>hi');
    });
  });

  test('dump tool reads deeply nested JSON without stack overflow', () {
    final b = StringBuffer('{"n":0,"data":');
    for (var i = 0; i < 3000; i++) {
      b.write('{"type":"third-party","packet":{"source":"A","destination":"B","path":[],"data":');
    }
    b.write('{"type":"status","text":"x"}');
    for (var i = 0; i < 3000; i++) {
      b.write('}}');
    }
    b.write('}');
    final record = encodeRecord(0, b.toString());
    expect(record['result'], 'refused');
    expect(record['refusal'], 'invalid-third-party-header');
    final parsed = parseJson('{"a":NaN,"b":Infinity,"c":-Infinity}') as Map;
    expect((parsed['a'] as double).isNaN, isTrue);
    expect(parsed['b'], double.infinity);
    expect(parsed['c'], double.negativeInfinity);
  });
}
