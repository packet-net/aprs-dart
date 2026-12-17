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

Never _refuse(String code, String message) => throw AprsEncodeError(message, code);

num? _optNumArg(Object? v, String what) {
  if (v == null) return null;
  if (v is num) return v;
  _refuse('not-a-number', '$what is not a number');
}

num _reqNumArg(Object? v, String what) {
  final n = _optNumArg(v, what);
  if (n == null) _refuse('not-a-number', '$what is not a number');
  return n;
}

String? _optStrArg(Object? v, String what, {String code = 'malformed'}) {
  if (v == null) return null;
  if (v is String) return v;
  _refuse(code, '$what is not text');
}

String _reqStrArg(Object? v, String what, {String code = 'malformed'}) {
  return _optStrArg(v, what, code: code) ?? '';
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
    if (args[e.key] != null) w[e.value] = _reqNumArg(args[e.key], e.key);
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
  if (args['symbol'] != null) b.symbol(_reqStrArg(args['symbol'], 'symbol', code: 'invalid-symbol'));
  final course = _optNumArg(args['course_degrees'], 'course_degrees');
  if (course != null) b.courseDegrees(course);
  final speedKnots = _optNumArg(args['speed_knots'], 'speed_knots');
  if (speedKnots != null) b.speedKnots(speedKnots);
  final speedKmh = _optNumArg(args['speed_kmh'], 'speed_kmh');
  if (speedKmh != null) b.speedKmh(speedKmh);
  final altFeet = _optNumArg(args['altitude_feet'], 'altitude_feet');
  if (altFeet != null) b.altitudeFeet(altFeet);
  final altM = _optNumArg(args['altitude_m'], 'altitude_m');
  if (altM != null) b.altitudeM(altM);
  if (args['comment'] != null) {
    b.comment(_reqStrArg(args['comment'], 'comment', code: 'text-reads-as-field'));
  }
  if (args['frequency'] != null) {
    final fRaw = args['frequency'];
    if (fRaw is! Map) _unsupported('frequency', 'not an object');
    final f = fRaw.cast<String, dynamic>();
    for (final key in f.keys) {
      if (!['mhz', 'tone', 'tone_value', 'offset_khz'].contains(key)) {
        _unsupported('frequency.$key', 'not a recipe key');
      }
    }
    final mhz = _reqNumArg(f['mhz'], 'frequency.mhz');
    final details = VoiceFrequency(
      mhz: mhz,
      tone: _optStrArg(f['tone'], 'frequency.tone'),
      toneValue: _optNumArg(f['tone_value'], 'frequency.tone_value'),
      offsetKhz: _optNumArg(f['offset_khz'], 'frequency.offset_khz'),
    );
    b.frequency(mhz, details);
  }
  final ambiguity = _optNumArg(args['ambiguity'], 'ambiguity');
  if (ambiguity != null) b.ambiguity(ambiguity);
  if (args['dao'] == true) b.dao();
  if (args['telemetry'] != null) {
    final tRaw = args['telemetry'];
    if (tRaw is! Map) _unsupported('telemetry', 'comment telemetry takes a sequence and analog values');
    final t = tRaw.cast<String, dynamic>();
    if (!t.containsKey('sequence') || !t.containsKey('analog')) {
      _unsupported('telemetry', 'comment telemetry takes a sequence and analog values');
    }
    final sequence = _reqNumArg(t['sequence'], 'telemetry.sequence');
    final analogRaw = t['analog'];
    if (analogRaw is! List) _refuse('malformed', 'telemetry analog is not an array');
    final analog = [for (final x in analogRaw) _reqNumArg(x, 'telemetry.analog value').toDouble()];
    final digital = _optNumArg(t['digital'], 'telemetry.digital');
    b.telemetry(sequence, analog, digital);
  }
  if (report != 'mic-e') {
    if (args['phg'] != null) {
      final pRaw = args['phg'];
      final p = pRaw is Map ? pRaw.cast<String, dynamic>() : <String, dynamic>{};
      b.phg(
        _reqNumArg(p['power'], 'phg.power'),
        _reqNumArg(p['height'], 'phg.height'),
        _reqNumArg(p['gain'], 'phg.gain'),
        _optNumArg(p['directivity'], 'phg.directivity') ?? 0,
        _optNumArg(p['beacons_per_hour'], 'phg.beacons_per_hour'),
      );
    }
    final rangeMiles = _optNumArg(args['range_miles'], 'range_miles');
    if (rangeMiles != null) b.rangeMiles(rangeMiles);
    if (args['compressed'] == true) b.compressed();
  }
  return b;
}

dynamic _builderFor(Map<String, dynamic> recipe) {
  final stationRaw = recipe['station'];
  final station = stationRaw is Map
      ? stationRaw.cast<String, dynamic>()
      : (stationRaw == null ? <String, dynamic>{'source': 'N0CALL'} : null);
  if (station == null) _unsupported('station', 'not an object');
  for (final key in station.keys) {
    if (!['source', 'destination', 'path'].contains(key)) {
      _unsupported('station.$key', 'not a station key');
    }
  }
  final sourceArg = station['source'];
  final source = sourceArg is String
      ? sourceArg
      : (sourceArg == null ? 'N0CALL' : _refuse('invalid-address', 'station source is not text'));
  var p = Aprs.from(source);
  final destinationArg = station['destination'];
  if (destinationArg != null) {
    p = p.to(_reqStrArg(destinationArg, 'station.destination', code: 'invalid-address'));
  }
  final pathRaw = station['path'];
  if (pathRaw != null) {
    if (pathRaw is! List) _refuse('invalid-path', 'station path is not an array');
    final entries = [for (final x in pathRaw) _reqStrArg(x, 'station.path entry', code: 'invalid-address')];
    if (entries.isNotEmpty) p = p.via(entries);
  }
  final reportRaw = recipe['report'];
  if (reportRaw is! String) _unsupported('report', 'missing report name');
  final report = reportRaw;
  final argsRaw = recipe['args'];
  if (argsRaw != null && argsRaw is! Map) _unsupported('args', 'not an object');
  final a = argsRaw is Map ? argsRaw.cast<String, dynamic>() : <String, dynamic>{};
  switch (report) {
    case 'position':
      _checkKeys(a, {'latitude', 'longitude', 'messaging', 'timestamp', ..._reportOptions}, report);
      final lat = _reqNumArg(a['latitude'], 'position.latitude');
      final lon = _reqNumArg(a['longitude'], 'position.longitude');
      final b = _positioned(p.position(lat, lon), a, report);
      if (a['messaging'] == true) b.messaging();
      if (a.containsKey('timestamp')) {
        final t = _reportTimestamp(a['timestamp']);
        b.timestamp(t.date, t.kind);
      }
      return b;
    case 'object':
      _checkKeys(a, {'name', 'latitude', 'longitude', 'timestamp', 'killed', ..._reportOptions}, report);
      final name = _reqStrArg(a['name'], 'object.name', code: 'invalid-name');
      final lat = _reqNumArg(a['latitude'], 'object.latitude');
      final lon = _reqNumArg(a['longitude'], 'object.longitude');
      final b = _positioned(p.object(name, lat, lon), a, report);
      if (a.containsKey('timestamp')) {
        final t = _reportTimestamp(a['timestamp']);
        b.timestamp(t.date, t.kind);
      }
      if (a['killed'] == true) b.killed();
      return b;
    case 'item':
      _checkKeys(a, {'name', 'latitude', 'longitude', 'killed', ..._reportOptions}, report);
      final name = _reqStrArg(a['name'], 'item.name', code: 'invalid-name');
      final lat = _reqNumArg(a['latitude'], 'item.latitude');
      final lon = _reqNumArg(a['longitude'], 'item.longitude');
      final b = _positioned(p.item(name, lat, lon), a, report);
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
      final lat = _reqNumArg(a['latitude'], 'mic-e.latitude');
      final lon = _reqNumArg(a['longitude'], 'mic-e.longitude');
      final b = _positioned(p.micE(lat, lon), a, report);
      if (a['mic_e_message'] != null) {
        b.micEMessage(_reqStrArg(a['mic_e_message'], 'mic_e_message', code: 'invalid-code'));
      }
      if (a['type_code'] != null || a['device_suffix'] != null) {
        b.deviceType(
          _optStrArg(a['type_code'], 'type_code', code: 'invalid-code'),
          _optStrArg(a['device_suffix'], 'device_suffix', code: 'invalid-code'),
        );
      }
      if (a['messaging'] != null) b.messaging(a['messaging'] == true);
      return b;
    case 'weather':
      final known = {'latitude', 'longitude', 'symbol', 'timestamp', ..._weatherValues.keys};
      _checkKeys(a, known, report);
      final w = _weatherOf(a);
      final hasLat = a.containsKey('latitude');
      final hasLon = a.containsKey('longitude');
      if (hasLat || hasLon) {
        final lat = _optNumArg(a['latitude'], 'weather.latitude');
        final lon = _optNumArg(a['longitude'], 'weather.longitude');
        if (lat == null || lon == null) {
          _refuse('missing-field', 'a weather report with a position needs both latitude and longitude');
        }
        if (a.containsKey('timestamp')) _when(a['timestamp']); // validate
        final b = p.weatherAt(w, lat, lon);
        if (a['symbol'] != null) b.symbol(_reqStrArg(a['symbol'], 'symbol', code: 'invalid-symbol'));
        if (a.containsKey('timestamp')) {
          final t = _reportTimestamp(a['timestamp']);
          b.timestamp(t.date, t.kind);
        }
        return b;
      }
      if (a['symbol'] != null) _unsupported('symbol', 'a positionless weather report has no symbol');
      if (!a.containsKey('timestamp')) return p.weather(w);
      final when = _when(a['timestamp']);
      if (when.format != 'mdhm') {
        _unsupported('timestamp', "a positionless weather report's timestamp is mdhm, not ${when.format}");
      }
      return p.weather(w, at: when.date);
    case 'message':
      _checkKeys(a, {'addressee', 'text', 'message_id', 'reply_ack'}, report);
      final addressee = _optStrArg(a['addressee'], 'message.addressee') ?? '';
      final text = _optStrArg(a['text'], 'message.text') ?? '';
      final b = p.message(addressee, text);
      if (a['message_id'] != null) b.messageId(a['message_id']);
      if (a['reply_ack'] != null) b.replyAck(_reqStrArg(a['reply_ack'], 'message.reply_ack'));
      return b;
    case 'ack':
    case 'reject':
      _checkKeys(a, {'addressee', 'message_id'}, report);
      final addressee = _optStrArg(a['addressee'], '$report.addressee') ?? '';
      final id = _optStrArg(a['message_id'], '$report.message_id') ?? '';
      return report == 'ack' ? p.ack(addressee, id) : p.reject(addressee, id);
    case 'bulletin':
      _checkKeys(a, {'id', 'group', 'text'}, report);
      return p.bulletin(
        _optStrArg(a['id'], 'bulletin.id') ?? '',
        _optStrArg(a['text'], 'bulletin.text') ?? '',
        _optStrArg(a['group'], 'bulletin.group') ?? '',
      );
    case 'status':
      _checkKeys(a, {'text', 'timestamp', 'locator', 'symbol', 'beam'}, report);
      final textRaw = a['text'];
      final b = p.status(textRaw is String ? textRaw : null);
      if (a.containsKey('timestamp')) {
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
        b.locator(
          _reqStrArg(a['locator'], 'status.locator'),
          a['symbol'] == null ? null : _reqStrArg(a['symbol'], 'status.symbol', code: 'invalid-symbol'),
        );
      } else if (a['symbol'] != null) {
        b.symbol(_reqStrArg(a['symbol'], 'status.symbol', code: 'invalid-symbol'));
      }
      if (a['beam'] != null) {
        final beamRaw = a['beam'];
        if (beamRaw is! Map) _refuse('malformed', 'status beam is not an object');
        final beam = beamRaw.cast<String, dynamic>();
        b.beam(
          _optStrArg(beam['heading_code'], 'beam.heading_code', code: 'invalid-code') ?? '',
          _optStrArg(beam['power_code'], 'beam.power_code', code: 'invalid-code') ?? '',
        );
      }
      return b;
    case 'telemetry':
      _checkKeys(a, {'sequence', 'analog', 'bits', 'comment'}, report);
      final sequence = _optNumArg(a['sequence'], 'telemetry.sequence');
      final analogRaw = a['analog'];
      List<num?>? analog;
      if (analogRaw != null) {
        if (analogRaw is! List) _refuse('malformed', 'telemetry.analog is not an array');
        analog = [for (final x in analogRaw) x == null ? null : _reqNumArg(x, 'telemetry.analog value')];
      }
      final bitsArg = a['bits'];
      final bits = bitsArg == null ? '00000000' : _reqStrArg(bitsArg, 'telemetry.bits');
      final b = p.telemetry(sequence, analog, bits);
      if (a['comment'] != null) b.comment(_reqStrArg(a['comment'], 'telemetry.comment'));
      return b;
    case 'telemetry-names':
    case 'telemetry-units':
      _checkKeys(a, {report == 'telemetry-names' ? 'names' : 'units', 'addressee'}, report);
      final key = report == 'telemetry-names' ? 'names' : 'units';
      final raw = a[key];
      final listRaw = raw is List ? raw : const [];
      if (raw != null && raw is! List) _refuse('malformed', '$report: $key is not an array');
      final list = [for (final e in listRaw) _reqStrArg(e, '$report.$key item')];
      final addressee = _optStrArg(a['addressee'], '$report.addressee');
      return report == 'telemetry-names' ? p.telemetryNames(list, addressee) : p.telemetryUnits(list, addressee);
    case 'telemetry-coefficients':
      _checkKeys(a, {'coefficients', 'addressee'}, report);
      final raw = a['coefficients'];
      final listRaw = raw is List ? raw : const [];
      if (raw != null && raw is! List) _refuse('malformed', 'telemetry-coefficients: coefficients is not an array');
      final coefficients = [for (final e in listRaw) _reqNumArg(e, 'telemetry coefficient')];
      return p.telemetryCoefficients(coefficients, _optStrArg(a['addressee'], 'telemetry-coefficients.addressee'));
    case 'telemetry-bits':
      _checkKeys(a, {'bits', 'project', 'addressee'}, report);
      return p.telemetryBits(
        _optStrArg(a['bits'], 'telemetry-bits.bits') ?? '',
        _optStrArg(a['project'], 'telemetry-bits.project'),
        _optStrArg(a['addressee'], 'telemetry-bits.addressee'),
      );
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
  } on ArgumentError catch (e) {
    return _Attempt(result: 'refused', reason: e.toString(), refusal: 'malformed');
  } on TypeError catch (e) {
    return _Attempt(result: 'refused', reason: e.toString(), refusal: 'malformed');
  }
}

RecipeResult buildRecipe(int n, Map<String, dynamic> recipe, [String write = 'tnc2']) {
  final args = (recipe['args'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{};
  final twice = _unitPairs.where((p) => args.containsKey(p[0]) && args.containsKey(p[1])).toList();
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
