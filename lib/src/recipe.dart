// The builder recipes of aprs-vectors ("Build records", and the `build` input of a case), mapped
// onto this library's builder API. Shared by the dump tool's build mode and the vectors test
// runner, so that both call the builder the same way.

import 'dart:typed_data';

import 'builder.dart';
import 'encode/common.dart' show refusalRank;
import 'errors.dart';
import 'types.dart';

class RecipeResult {
  final String result; // built, refused, unsupported
  final String? reason;
  final String? refusal;
  final Uint8List? bytes;
  final BuiltPacket? packet;
  final bool viaTool;

  const RecipeResult({required this.result, this.reason, this.refusal, this.bytes, this.packet, this.viaTool = false});
}

class _Unsupported implements Exception {
  final String message;
  _Unsupported(this.message);
}

class _Attempt {
  final String result;
  final String? reason;
  final String? refusal;
  final BuiltPacket? packet;
  final Uint8List? bytes;
  final bool viaTool;
  const _Attempt({required this.result, this.reason, this.refusal, this.packet, this.bytes, this.viaTool = false});
}

Never _unsupported(String key, String why) => throw _Unsupported('$key: $why');

num? _optNum(Map m, String key) {
  final v = m[key];
  return v == null ? null : v as num;
}

String? _optStr(Map m, String key) {
  final v = m[key];
  return v?.toString();
}

void _checkKeys(Map args, Set<String> known, String report) {
  for (final key in args.keys) {
    if (!known.contains(key)) {
      _unsupported(key.toString(), 'the aprs-dart builder has no way to give it for a $report');
    }
  }
}

const _positionedOptions = [
  'symbol',
  'course_degrees',
  'speed_knots',
  'speed_kmh',
  'altitude_feet',
  'altitude_m',
  'comment',
  'frequency',
  'ambiguity',
  'dao',
  'telemetry',
];

const _reportOptions = [..._positionedOptions, 'phg', 'range_miles', 'compressed'];

const _weatherValues = {
  'wind_direction_degrees': 'windDirectionDegrees',
  'wind_speed_mph': 'windSpeedMph',
  'wind_gust_mph': 'windGustMph',
  'temperature_f': 'temperatureF',
  'rain_1h_in': 'rain1hIn',
  'rain_24h_in': 'rain24hIn',
  'rain_midnight_in': 'rainMidnightIn',
  'humidity_percent': 'humidityPercent',
  'pressure_mbar': 'pressureMbar',
  'luminosity_w_m2': 'luminosityWM2',
  'snow_24h_in': 'snow24hIn',
  'temperature_c': 'temperatureC',
  'rain_1h_mm': 'rain1hMm',
  'rain_24h_mm': 'rain24hMm',
  'rain_midnight_mm': 'rainMidnightMm',
};

const _unitPairs = [
  ['speed_knots', 'speed_kmh'],
  ['altitude_feet', 'altitude_m'],
];

class _When {
  final DateTime date;
  final String? format;
  _When(this.date, this.format);
}

_When _when(Object? t) {
  if (t is! Map || t['utc'] is! String) _unsupported('timestamp', 'it has no utc time');
  final date = DateTime.tryParse(t['utc'] as String);
  if (date == null) _unsupported('timestamp', '${t['utc']} is not a time');
  return _When(date, t['format']?.toString());
}

({DateTime date, String kind}) _reportTimestamp(Object? t) {
  final w = _when(t);
  if (w.format == 'dhm') return (date: w.date, kind: 'dhm-zulu');
  if (w.format == 'hms') return (date: w.date, kind: 'hms');
  _unsupported('timestamp', 'the builder writes a ${w.format} timestamp only on a positionless weather report');
}

WeatherInput _weatherOf(Map args) {
  final w = <String, num?>{};
  for (final e in _weatherValues.entries) {
    if (args[e.key] != null) w[e.value] = args[e.key] as num;
  }
  return WeatherInput(
    windDirectionDegrees: w['windDirectionDegrees'],
    windSpeedMph: w['windSpeedMph'],
    windGustMph: w['windGustMph'],
    temperatureF: w['temperatureF'],
    rain1hIn: w['rain1hIn'],
    rain24hIn: w['rain24hIn'],
    rainMidnightIn: w['rainMidnightIn'],
    humidityPercent: w['humidityPercent'],
    pressureMbar: w['pressureMbar'],
    luminosityWM2: w['luminosityWM2'],
    snow24hIn: w['snow24hIn'],
    temperatureC: w['temperatureC'],
    rain1hMm: w['rain1hMm'],
    rain24hMm: w['rain24hMm'],
    rainMidnightMm: w['rainMidnightMm'],
  );
}

dynamic _positioned(dynamic b, Map args, String report) {
  if (args['symbol'] != null) b.symbol(args['symbol']);
  if (args['course_degrees'] != null) b.courseDegrees(args['course_degrees'] as num);
  if (args['speed_knots'] != null) b.speedKnots(args['speed_knots'] as num);
  if (args['speed_kmh'] != null) b.speedKmh(args['speed_kmh'] as num);
  if (args['altitude_feet'] != null) b.altitudeFeet(args['altitude_feet'] as num);
  if (args['altitude_m'] != null) b.altitudeM(args['altitude_m'] as num);
  if (args['comment'] != null) b.comment(args['comment'].toString());
  if (args['frequency'] != null) {
    final f = args['frequency'] as Map;
    for (final key in f.keys) {
      if (!['mhz', 'tone', 'tone_value', 'offset_khz'].contains(key)) {
        _unsupported('frequency.$key', 'not a recipe key');
      }
    }
    final details = VoiceFrequency(
      mhz: f['mhz'] as num,
      tone: _optStr(f, 'tone'),
      toneValue: _optNum(f, 'tone_value'),
      offsetKhz: _optNum(f, 'offset_khz'),
    );
    b.frequency(f['mhz'] as num, details);
  }
  if (args['ambiguity'] != null) b.ambiguity(args['ambiguity'] as num);
  if (args['dao'] == true) b.dao();
  if (args['telemetry'] != null) {
    final t = args['telemetry'] as Map;
    if (t['sequence'] == null || t['analog'] == null) {
      _unsupported('telemetry', 'comment telemetry takes a sequence and analog values');
    }
    final analog = [for (final x in t['analog'] as List) (x as num).toDouble()];
    final digital = _optNum(t, 'digital');
    b.telemetry(t['sequence'] as num, analog, digital);
  }
  if (report != 'mic-e') {
    if (args['phg'] != null) {
      final p = args['phg'] as Map;
      b.phg(
        p['power'] as num,
        p['height'] as num,
        p['gain'] as num,
        p['directivity'] as num? ?? 0,
        _optNum(p, 'beacons_per_hour'),
      );
    }
    if (args['range_miles'] != null) b.rangeMiles(args['range_miles'] as num);
    if (args['compressed'] == true) b.compressed();
  }
  return b;
}

dynamic _builderFor(Map<String, dynamic> recipe) {
  final station = (recipe['station'] as Map).cast<String, dynamic>();
  for (final key in station.keys) {
    if (!['source', 'destination', 'path'].contains(key)) {
      _unsupported('station.$key', 'not a station key');
    }
  }
  var p = Aprs.from(station['source'].toString());
  if (station['destination'] != null) p = p.to(station['destination'].toString());
  final path = station['path'] as List?;
  if (path != null && path.isNotEmpty) p = p.via([for (final x in path) x.toString()]);
  final report = recipe['report'] as String;
  final a = (recipe['args'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  switch (report) {
    case 'position':
      _checkKeys(a, {'latitude', 'longitude', 'messaging', 'timestamp', ..._reportOptions}, report);
      final b = _positioned(p.position(a['latitude'] as num, a['longitude'] as num), a, report);
      if (a['messaging'] == true) b.messaging();
      if (a['timestamp'] != null) {
        final t = _reportTimestamp(a['timestamp']);
        b.timestamp(t.date, t.kind);
      }
      return b;
    case 'object':
      _checkKeys(a, {'name', 'latitude', 'longitude', 'timestamp', 'killed', ..._reportOptions}, report);
      final b = _positioned(p.object(a['name'].toString(), a['latitude'] as num, a['longitude'] as num), a, report);
      if (a['timestamp'] != null) {
        final t = _reportTimestamp(a['timestamp']);
        b.timestamp(t.date, t.kind);
      }
      if (a['killed'] == true) b.killed();
      return b;
    case 'item':
      _checkKeys(a, {'name', 'latitude', 'longitude', 'killed', ..._reportOptions}, report);
      final b = _positioned(p.item(a['name'].toString(), a['latitude'] as num, a['longitude'] as num), a, report);
      if (a['killed'] == true) b.killed();
      return b;
    case 'mic-e':
      _checkKeys(a, {
        'latitude',
        'longitude',
        'mic_e_message',
        'messaging',
        'type_code',
        'device_suffix',
        ..._positionedOptions,
      }, report);
      final b = _positioned(p.micE(a['latitude'] as num, a['longitude'] as num), a, report);
      if (a['mic_e_message'] != null) b.micEMessage(a['mic_e_message'].toString());
      if (a['type_code'] != null || a['device_suffix'] != null) {
        b.deviceType(_optStr(a, 'type_code'), _optStr(a, 'device_suffix'));
      }
      if (a['messaging'] != null) b.messaging(a['messaging'] == true);
      return b;
    case 'weather':
      final known = {'latitude', 'longitude', 'symbol', 'timestamp', ..._weatherValues.keys};
      _checkKeys(a, known, report);
      final w = _weatherOf(a);
      if (a['latitude'] != null || a['longitude'] != null) {
        if (a['timestamp'] != null) {
          _when(a['timestamp']); // validate
        }
        final b = p.weatherAt(w, a['latitude'] as num, a['longitude'] as num);
        if (a['symbol'] != null) b.symbol(a['symbol']);
        if (a['timestamp'] != null) {
          final t = _reportTimestamp(a['timestamp']);
          b.timestamp(t.date, t.kind);
        }
        return b;
      }
      if (a['symbol'] != null) _unsupported('symbol', 'a positionless weather report has no symbol');
      if (a['timestamp'] == null) return p.weather(w);
      final when = _when(a['timestamp']);
      if (when.format != 'mdhm') {
        _unsupported('timestamp', "a positionless weather report's timestamp is mdhm, not ${when.format}");
      }
      return p.weather(w, at: when.date);
    case 'message':
      _checkKeys(a, {'addressee', 'text', 'message_id', 'reply_ack'}, report);
      final b = p.message(a['addressee']?.toString() ?? '', a['text']?.toString() ?? '');
      if (a['message_id'] != null) b.messageId(a['message_id']);
      if (a['reply_ack'] != null) b.replyAck(a['reply_ack'].toString());
      return b;
    case 'ack':
    case 'reject':
      _checkKeys(a, {'addressee', 'message_id'}, report);
      return report == 'ack'
          ? p.ack(a['addressee']?.toString() ?? '', a['message_id']?.toString() ?? '')
          : p.reject(a['addressee']?.toString() ?? '', a['message_id']?.toString() ?? '');
    case 'bulletin':
      _checkKeys(a, {'id', 'group', 'text'}, report);
      return p.bulletin(a['id']?.toString() ?? '', a['text']?.toString() ?? '', a['group']?.toString() ?? '');
    case 'status':
      _checkKeys(a, {'text', 'timestamp', 'locator', 'symbol', 'beam'}, report);
      final b = p.status(a['text']?.toString());
      if (a['timestamp'] != null) {
        final when = _when(a['timestamp']);
        final date = when.date;
        if (when.format == 'dhm') {
          b.timestamp(date);
        } else if (when.format == 'hms') {
          b.timestamp(AprsTimestamp('hms', hour: date.hour, minute: date.minute, second: date.second));
        } else if (when.format == 'mdhm') {
          b.timestamp(AprsTimestamp('mdhm', month: date.month, day: date.day, hour: date.hour, minute: date.minute));
        } else {
          _unsupported('timestamp', '${when.format} is not a timestamp form');
        }
      }
      if (a['locator'] != null) {
        b.locator(a['locator'].toString(), a['symbol']?.toString());
      } else if (a['symbol'] != null) {
        b.symbol(a['symbol']);
      }
      if (a['beam'] != null) {
        final beam = a['beam'] as Map;
        b.beam(beam['heading_code']?.toString() ?? '', beam['power_code']?.toString() ?? '');
      }
      return b;
    case 'telemetry':
      _checkKeys(a, {'sequence', 'analog', 'bits', 'comment'}, report);
      final analogRaw = a['analog'] as List?;
      final analog = analogRaw == null ? null : [for (final x in analogRaw) x == null ? null : x as num];
      final b = p.telemetry(a['sequence'] as num?, analog, a['bits']?.toString() ?? '00000000');
      if (a['comment'] != null) b.comment(a['comment'].toString());
      return b;
    case 'telemetry-names':
      _checkKeys(a, {'names', 'addressee'}, report);
      return p.telemetryNames(
        (a['names'] as List? ?? const []).map((e) => e.toString()).toList(),
        a['addressee']?.toString(),
      );
    case 'telemetry-units':
      _checkKeys(a, {'units', 'addressee'}, report);
      return p.telemetryUnits(
        (a['units'] as List? ?? const []).map((e) => e.toString()).toList(),
        a['addressee']?.toString(),
      );
    case 'telemetry-coefficients':
      _checkKeys(a, {'coefficients', 'addressee'}, report);
      return p.telemetryCoefficients(
        (a['coefficients'] as List? ?? const []).map((e) => e as num).toList(),
        a['addressee']?.toString(),
      );
    case 'telemetry-bits':
      _checkKeys(a, {'bits', 'project', 'addressee'}, report);
      return p.telemetryBits(a['bits']?.toString() ?? '', a['project']?.toString(), a['addressee']?.toString());
    default:
      return _unsupported('report', 'the aprs-dart builder has no $report report');
  }
}

_Attempt _buildOnce(Map<String, dynamic> recipe, String write) {
  try {
    final packet = _builderFor(recipe).build() as BuiltPacket;
    try {
      final bytes = write == 'ax25' ? packet.toAx25() : packet.toTnc2Bytes();
      return _Attempt(result: 'built', bytes: bytes, packet: packet);
    } on AprsEncodeError catch (e) {
      return _Attempt(result: 'refused', reason: e.message, refusal: e.code, packet: packet);
    }
  } on _Unsupported catch (e) {
    return _Attempt(result: 'unsupported', reason: e.message);
  } on AprsEncodeError catch (e) {
    return _Attempt(result: 'refused', reason: e.message, refusal: e.code);
  } on RangeError catch (e) {
    return _Attempt(result: 'refused', reason: e.message, refusal: 'invalid-symbol', viaTool: true);
  }
}

RecipeResult buildRecipe(int n, Map<String, dynamic> recipe, [String write = 'tnc2']) {
  final args = (recipe['args'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  final twice = _unitPairs.where((p) => args[p[0]] != null && args[p[1]] != null).toList();
  if (twice.isNotEmpty) {
    _Attempt runWithout(int index) {
      final a = <String, dynamic>{...args};
      for (final pair in twice) {
        a.remove(pair[index]);
      }
      final r = {...recipe, 'args': a};
      return _buildOnce(r, write);
    }

    final results = [runWithout(1), runWithout(0)];
    for (final r in results) {
      if (r.result == 'unsupported') {
        return RecipeResult(result: 'unsupported', reason: r.reason);
      }
    }
    var best = _Attempt(
      result: 'refused',
      reason: '${twice.map((p) => '${p[0]} and ${p[1]}').join(', ')} given together',
      refusal: 'value-given-twice',
      viaTool: true,
    );
    for (final r in results) {
      if (r.result == 'refused' && refusalRank(r.refusal!) < refusalRank(best.refusal!)) {
        best = r;
      }
    }
    return RecipeResult(
      result: best.result,
      reason: best.reason,
      refusal: best.refusal,
      bytes: best.bytes,
      packet: best.packet,
      viaTool: best.viaTool,
    );
  }
  final once = _buildOnce(recipe, write);
  return RecipeResult(
    result: once.result,
    reason: once.reason,
    refusal: once.refusal,
    bytes: once.bytes,
    packet: once.packet,
    viaTool: once.viaTool,
  );
}
