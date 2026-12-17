// The conformance vectors' language-neutral form (https://github.com/packet-net/aprs-vectors):
// snake_case names, empty values left out, booleans only when true, timestamps and symbols as
// sent. Used by the conformance tests and the differential dump, and handy for comparing this
// library with another implementation.

import 'dart:typed_data';

import 'codes.dart';
import 'diagnostics.dart';
import 'errors.dart';
import 'types.dart';

typedef Neutral = Map<String, dynamic>;

void _put(Neutral o, String key, Object? value) {
  if (value == null || value == false || value == '') return;
  if (value is List && value.isEmpty) return;
  o[key] = value;
}

String _pad(int n, int width) => n.toString().padLeft(width, '0');

/// A timestamp as sent: `092345z`, `092345/`, `234517h` or `10090556`.
String formatTimestamp(AprsTimestamp t) {
  switch (t.kind) {
    case 'dhm-zulu':
      return '${_pad(t.day, 2)}${_pad(t.hour, 2)}${_pad(t.minute, 2)}z';
    case 'dhm-local':
      return '${_pad(t.day, 2)}${_pad(t.hour, 2)}${_pad(t.minute, 2)}/';
    case 'hms':
      return '${_pad(t.hour, 2)}${_pad(t.minute, 2)}${_pad(t.second, 2)}h';
    case 'mdhm':
      return '${_pad(t.month, 2)}${_pad(t.day, 2)}${_pad(t.hour, 2)}${_pad(t.minute, 2)}';
  }
  return '';
}

/// Parses a timestamp as sent; `null` if it is not one.
AprsTimestamp? parseTimestamp(String text) {
  var m = RegExp(r'^([0-9]{2})([0-9]{2})([0-9]{2})([z/h])$').firstMatch(text);
  if (m != null) {
    final a = int.parse(m.group(1)!);
    final b = int.parse(m.group(2)!);
    final c = int.parse(m.group(3)!);
    final k = m.group(4)!;
    if (k == 'z') return AprsTimestamp('dhm-zulu', day: a, hour: b, minute: c);
    if (k == '/') return AprsTimestamp('dhm-local', day: a, hour: b, minute: c);
    return AprsTimestamp('hms', hour: a, minute: b, second: c);
  }
  m = RegExp(r'^([0-9]{2})([0-9]{2})([0-9]{2})([0-9]{2})$').firstMatch(text);
  if (m != null) {
    return AprsTimestamp('mdhm',
        month: int.parse(m.group(1)!),
        day: int.parse(m.group(2)!),
        hour: int.parse(m.group(3)!),
        minute: int.parse(m.group(4)!));
  }
  return null;
}

String _sym(AprsSymbol s) => '${s.table}${s.code}';

Neutral _compressionN(CompressionType c) => {'fix': c.fix, 'source': c.source, 'origin': c.origin};

Neutral _phgN(Phg p) {
  final o = <String, dynamic>{'power': p.power, 'height': p.height, 'gain': p.gain, 'directivity': p.directivity};
  _put(o, 'beacons_per_hour', p.beaconsPerHour);
  return o;
}

Neutral _dfsN(Dfs d) => {'strength': d.strength, 'height': d.height, 'gain': d.gain, 'directivity': d.directivity};

Neutral _areaN(AreaObject a) {
  final o = <String, dynamic>{'shape': a.shape, 'color': a.color, 'lat_offset': a.latOffset, 'lon_offset': a.lonOffset};
  _put(o, 'corridor_width_miles', a.corridorWidthMiles);
  return o;
}

Neutral _dfBearingN(DfBearing d) => {
      'bearing_degrees': d.bearingDegrees,
      'number': d.number,
      'range': d.range,
      'quality': d.quality,
    };

Neutral _stormN(Storm s) {
  final o = <String, dynamic>{'type': s.type};
  _put(o, 'sustained_wind_knots', s.sustainedWindKnots);
  _put(o, 'gust_knots', s.gustKnots);
  _put(o, 'central_pressure_mbar', s.centralPressureMbar);
  _put(o, 'hurricane_radius_nm', s.hurricaneRadiusNm);
  _put(o, 'tropical_storm_radius_nm', s.tropicalStormRadiusNm);
  _put(o, 'whole_gale_radius_nm', s.wholeGaleRadiusNm);
  return o;
}

Neutral _daoN(Dao d) => {'datum': d.datum, 'precision': d.precision};

Neutral _telemetryN(CommentTelemetry t) {
  final o = <String, dynamic>{
    'sequence': t.sequence,
    'analog': [...t.analog]
  };
  _put(o, 'digital', t.digital);
  return o;
}

Neutral _frequencyN(VoiceFrequency f) {
  final o = <String, dynamic>{'mhz': f.mhz};
  _put(o, 'tone', f.tone);
  _put(o, 'tone_value', f.toneValue);
  _put(o, 'offset_khz', f.offsetKhz);
  _put(o, 'range', f.range);
  _put(o, 'range_km', f.rangeKm);
  _put(o, 'narrow', f.narrow);
  _put(o, 'ten_khz_resolution', f.tenKhzResolution);
  return o;
}

Neutral _weatherN(Weather w) {
  final o = <String, dynamic>{};
  _put(o, 'wind_direction_degrees', w.windDirectionDegrees);
  _put(o, 'wind_speed_mph', w.windSpeedMph);
  _put(o, 'wind_gust_mph', w.windGustMph);
  _put(o, 'temperature_f', w.temperatureF);
  _put(o, 'rain_1h_in', w.rain1hIn);
  _put(o, 'rain_24h_in', w.rain24hIn);
  _put(o, 'rain_midnight_in', w.rainMidnightIn);
  _put(o, 'rain_raw', w.rainRaw);
  _put(o, 'humidity_percent', w.humidityPercent);
  _put(o, 'pressure_mbar', w.pressureMbar);
  _put(o, 'luminosity_w_m2', w.luminosityWM2);
  _put(o, 'snow_24h_in', w.snow24hIn);
  _put(o, 'software', w.software);
  _put(o, 'unit', w.unit);
  final extra = w.extra;
  if (extra != null && extra.isNotEmpty) {
    o['extra'] = [
      for (final e in extra) {'letter': e.letter, 'value': e.value}
    ];
  }
  return o;
}

void _positionedN(Neutral o, PositionedFields d) {
  o['latitude'] = d.latitude;
  o['longitude'] = d.longitude;
  _put(o, 'ambiguity', (d.ambiguity ?? 0) == 0 ? null : d.ambiguity);
  o['symbol'] = _sym(d.symbol);
  _put(o, 'compressed', d.compressed);
  if (d.compression != null) o['compression'] = _compressionN(d.compression!);
  _put(o, 'course_degrees', d.courseDegrees);
  _put(o, 'speed_knots', d.speedKnots);
  _put(o, 'altitude_feet', d.altitudeFeet);
  if (d.phg != null) o['phg'] = _phgN(d.phg!);
  _put(o, 'range_miles', d.rangeMiles);
  if (d.dfs != null) o['dfs'] = _dfsN(d.dfs!);
  if (d.area != null) o['area'] = _areaN(d.area!);
  if (d.dfBearing != null) o['df_bearing'] = _dfBearingN(d.dfBearing!);
  if (d.storm != null) o['storm'] = _stormN(d.storm!);
  if (d.dao != null) o['dao'] = _daoN(d.dao!);
  if (d.telemetry != null) o['telemetry'] = _telemetryN(d.telemetry!);
  if (d.frequency != null) o['frequency'] = _frequencyN(d.frequency!);
  if (d.weather != null) o['weather'] = _weatherN(d.weather!);
  _put(o, 'signpost', d.signpost);
  _put(o, 'comment', d.comment);
}

/// Formats a path entry as the neutral form writes it: `WIDE1-1`, or `N2GH*` when used.
String pathEntryN(PathEntry e) => e.used ? '${e.address}*' : e.address;

/// A packet's data in the neutral form.
Neutral toNeutralData(AprsData d) {
  // A third-party chain is walked without recursion, so data a caller nested thousands deep
  // converts without a stack overflow.
  final chain = <AprsPacket>[];
  var level = d;
  while (level is ThirdParty) {
    chain.add(level.packet);
    level = level.packet.data;
  }
  var o = _toNeutralLevel(level);
  for (var i = chain.length - 1; i >= 0; i--) {
    o = {'type': 'third-party', 'packet': _toNeutralInner(chain[i], o)};
  }
  return o;
}

Neutral _toNeutralLevel(AprsData d) {
  final o = <String, dynamic>{'type': d.type};
  if (d is PositionReport) {
    if (d.timestamp != null) o['timestamp'] = formatTimestamp(d.timestamp!);
    _put(o, 'messaging', d.messaging);
    _positionedN(o, d);
  } else if (d is MicEReport) {
    o['mic_e_message'] = d.micEMessage;
    _put(o, 'old_data', d.oldData);
    _put(o, 'type_code', d.typeCode);
    _put(o, 'device_suffix', d.deviceSuffix);
    _put(o, 'locator', d.locator);
    if (d.legacyTelemetry != null && d.legacyTelemetry!.isNotEmpty) o['legacy_telemetry'] = [...d.legacyTelemetry!];
    _put(o, 'destination_ssid', (d.destinationSsid ?? 0) == 0 ? null : d.destinationSsid);
    _positionedN(o, d);
  } else if (d is ObjectReport) {
    o['name'] = d.name;
    _put(o, 'killed', d.killed);
    if (d.timestamp != null) o['timestamp'] = formatTimestamp(d.timestamp!);
    _positionedN(o, d);
  } else if (d is ItemReport) {
    o['name'] = d.name;
    _put(o, 'killed', d.killed);
    _positionedN(o, d);
  } else if (d is Message) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'text', d.text);
    _put(o, 'message_id', d.messageId);
    if (d.replyAck != null) o['reply_ack'] = d.replyAck;
  } else if (d is Ack) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'acked_id', d.ackedId);
    if (d.replyAck != null) o['reply_ack'] = d.replyAck;
  } else if (d is Reject) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'rejected_id', d.rejectedId);
    if (d.replyAck != null) o['reply_ack'] = d.replyAck;
  } else if (d is Bulletin) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'text', d.text);
    _put(o, 'message_id', d.messageId);
  } else if (d is NwsBulletin) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'text', d.text);
    _put(o, 'message_id', d.messageId);
  } else if (d is TelemetryNames) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'names', [...d.names]);
    _put(o, 'message_id', d.messageId);
  } else if (d is TelemetryUnits) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'units', [...d.units]);
    _put(o, 'message_id', d.messageId);
  } else if (d is TelemetryCoefficients) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'coefficients', [...d.coefficients]);
    _put(o, 'message_id', d.messageId);
  } else if (d is TelemetryBits) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'bits', d.bits);
    _put(o, 'project', d.project);
    _put(o, 'message_id', d.messageId);
  } else if (d is DirectedQuery) {
    _put(o, 'addressee', d.addressee);
    _put(o, 'query_type', d.queryType);
    _put(o, 'target', d.target);
  } else if (d is StatusReport) {
    if (d.timestamp != null) o['timestamp'] = formatTimestamp(d.timestamp!);
    _put(o, 'locator', d.locator);
    if (d.symbol != null) o['symbol'] = _sym(d.symbol!);
    if (d.beam != null) {
      o['beam'] = {'heading_code': d.beam!.headingCode, 'power_code': d.beam!.powerCode};
    }
    _put(o, 'text', d.text);
  } else if (d is TelemetryReport) {
    _put(o, 'sequence', d.sequence);
    if (d.analog.isNotEmpty) o['analog'] = [...d.analog];
    _put(o, 'bits', d.bits);
    _put(o, 'comment', d.comment);
  } else if (d is WeatherReport) {
    if (d.timestamp != null) o['timestamp'] = formatTimestamp(d.timestamp!);
    o['weather'] = _weatherN(d.weather);
    _put(o, 'comment', d.comment);
  } else if (d is RawWeather) {
    o['format'] = d.format;
    _put(o, 'data', d.data);
  } else if (d is NmeaSentence) {
    _put(o, 'sentence', d.sentence);
    _put(o, 'has_checksum', d.hasChecksum);
    _put(o, 'latitude', d.latitude);
    _put(o, 'longitude', d.longitude);
    _put(o, 'fix', d.fix);
    _put(o, 'course_degrees', d.courseDegrees);
    _put(o, 'speed_knots', d.speedKnots);
    _put(o, 'altitude_m', d.altitudeM);
    _put(o, 'time', d.time);
    _put(o, 'waypoint', d.waypoint);
    _put(o, 'comment', d.comment);
  } else if (d is MaidenheadBeacon) {
    _put(o, 'locator', d.locator);
    _put(o, 'comment', d.comment);
  } else if (d is Query) {
    _put(o, 'query_type', d.queryType);
    if (d.footprint != null) {
      o['footprint'] = {
        'latitude': d.footprint!.latitude,
        'longitude': d.footprint!.longitude,
        'radius_miles': d.footprint!.radiusMiles,
      };
    }
  } else if (d is Capabilities) {
    if (d.capabilities.isNotEmpty) {
      o['capabilities'] = [
        for (final c in d.capabilities) [...c]
      ];
    }
  } else if (d is UserDefined) {
    o['user_id'] = d.userId;
    o['packet_type'] = d.packetType;
    _put(o, 'data', d.data);
  } else if (d is TestData) {
    _put(o, 'data', d.data);
  } else if (d is AgreloDf) {
    o['bearing_degrees'] = d.bearingDegrees;
    o['quality'] = d.quality;
  } else if (d is Unrecognized) {
    o['reason'] = d.reason;
  }
  return o;
}

Neutral _toNeutralInner(AprsPacket p, Neutral data) {
  final o = <String, dynamic>{'source': p.source, 'destination': p.destination};
  _put(o, 'path', p.path.map(pathEntryN).toList());
  o['data'] = data;
  _put(o, 'diagnostics', p.diagnostics.map(formatDiagnostic).toList());
  return o;
}

/// A packet's header in the neutral form.
Neutral toNeutralHeader(AprsPacket p) {
  final o = <String, dynamic>{'source': p.source, 'destination': p.destination};
  _put(o, 'path', p.path.map(pathEntryN).toList());
  final q = p.qConstruct;
  if (q != null) {
    final qo = <String, dynamic>{'construct': q.construct};
    _put(qo, 'station', q.station);
    o['q_construct'] = qo;
  }
  return o;
}

/// A packet in the neutral form: `{header, data, diagnostics}`.
Neutral toNeutralPacket(AprsPacket p) {
  final o = <String, dynamic>{'header': toNeutralHeader(p), 'data': toNeutralData(p.data)};
  _put(o, 'diagnostics', p.diagnostics.map(formatDiagnostic).toList());
  return o;
}

// ---- from the neutral form

Object? _withoutAbsent(Object? v, [int depth = 0]) {
  if (depth > 32) return v;
  if (v is List) return [for (final x in v) _withoutAbsent(x, depth + 1)];
  if (v is Map) {
    final out = <String, dynamic>{};
    for (final e in v.entries) {
      if (e.value != null && e.value != false) {
        out[e.key.toString()] = _withoutAbsent(e.value, depth + 1);
      }
    }
    return out;
  }
  return v;
}

Map<String, dynamic> _asMap(Object? v) => v is Map ? v.cast<String, dynamic>() : <String, dynamic>{};

class _ShapeBuilder {
  final List<ShapeFault> faults;
  _ShapeBuilder(this.faults);

  num? optNum(Map<String, dynamic> o, String key, {String? what}) {
    final v = o[key];
    if (v == null) return null;
    if (v is num) return v;
    faults.add(ShapeFault('not-a-number', '${what ?? 'data'}: $key is not a number'));
    return null;
  }

  String? optStr(Map<String, dynamic> o, String key, {String? what}) {
    final v = o[key];
    if (v == null) return null;
    if (v is String) return v;
    faults.add(ShapeFault('malformed', '${what ?? 'data'}: $key is not a string'));
    return null;
  }

  String reqStr(Map<String, dynamic> o, String key, String what, {String? standIn, bool text = false}) {
    final v = o[key];
    if (v is String) return v;
    if (v == null) {
      if (text) return '';
      faults.add(ShapeFault('missing-field', '$what needs $key'));
    } else {
      faults.add(ShapeFault('malformed', '$what: $key is not a string'));
    }
    return standIn ?? '';
  }

  num? reqNum(Map<String, dynamic> o, String key, String what, {num? standIn}) {
    final v = o[key];
    if (v is num) return v;
    if (v == null) {
      if (standIn == null) faults.add(ShapeFault('missing-field', '$what needs $key'));
      return standIn;
    }
    faults.add(ShapeFault('not-a-number', '$what: $key is not a number'));
    return standIn;
  }

  List<dynamic> reqList(Map<String, dynamic> o, String key, String what, {List<dynamic>? standIn}) {
    final v = o[key];
    if (v is List) return v;
    if (v == null) {
      if (standIn == null) faults.add(ShapeFault('missing-field', '$what needs $key'));
      return standIn ?? [];
    }
    faults.add(ShapeFault('malformed', '$what: $key is not an array'));
    return standIn ?? [];
  }
}

AprsSymbol _symbolFrom(Object? text) {
  final t = text == null ? '' : text.toString();
  if (t.isEmpty) return const AprsSymbol('', '');
  if (t.length == 1) return AprsSymbol(t.substring(0, 1), '');
  return AprsSymbol(t.substring(0, 1), t.substring(1));
}

AprsTimestamp _timestampFrom(Object? text) {
  final t = parseTimestamp(text.toString());
  if (t == null) throw RangeError('not a timestamp: $text');
  return t;
}

Weather _weatherFrom(Map<String, dynamic> w, List<ShapeFault> faults) {
  final b = _ShapeBuilder(faults);
  final weather = Weather(
    windDirectionDegrees: b.optNum(w, 'wind_direction_degrees', what: 'weather'),
    windSpeedMph: b.optNum(w, 'wind_speed_mph', what: 'weather'),
    windGustMph: b.optNum(w, 'wind_gust_mph', what: 'weather'),
    temperatureF: b.optNum(w, 'temperature_f', what: 'weather'),
    rain1hIn: b.optNum(w, 'rain_1h_in', what: 'weather'),
    rain24hIn: b.optNum(w, 'rain_24h_in', what: 'weather'),
    rainMidnightIn: b.optNum(w, 'rain_midnight_in', what: 'weather'),
    rainRaw: b.optNum(w, 'rain_raw', what: 'weather'),
    humidityPercent: b.optNum(w, 'humidity_percent', what: 'weather'),
    pressureMbar: b.optNum(w, 'pressure_mbar', what: 'weather'),
    luminosityWM2: b.optNum(w, 'luminosity_w_m2', what: 'weather'),
    snow24hIn: b.optNum(w, 'snow_24h_in', what: 'weather'),
    software: b.optStr(w, 'software', what: 'weather'),
    unit: b.optStr(w, 'unit', what: 'weather'),
  );
  if (w['extra'] != null) {
    if (w['extra'] is List) {
      weather.extra = [
        for (final e in w['extra'] as List)
          if (e is Map)
            ExtraWeatherField(
              letter: e['letter']?.toString() ?? '',
              value: e['value']?.toString() ?? '',
            )
          else
            ExtraWeatherField(),
      ];
    } else {
      faults.add(const ShapeFault('malformed', 'weather: extra is not an array'));
    }
  }
  return weather;
}

void _positionedFrom(PositionedFields o, Map<String, dynamic> d, _ShapeBuilder b, String what) {
  o.latitude = b.reqNum(d, 'latitude', what, standIn: 0)!;
  o.longitude = b.reqNum(d, 'longitude', what, standIn: 0)!;
  o.ambiguity = b.optNum(d, 'ambiguity', what: what);
  o.symbol = _symbolFrom(d['symbol']);
  if (d['compressed'] == true) o.compressed = true;
  if (d['compression'] is Map) {
    final c = _asMap(d['compression']);
    o.compression = CompressionType(
      fix: c['fix']?.toString() ?? '',
      source: c['source']?.toString() ?? '',
      origin: c['origin']?.toString() ?? '',
    );
  }
  o.courseDegrees = b.optNum(d, 'course_degrees', what: what);
  o.speedKnots = b.optNum(d, 'speed_knots', what: what);
  o.altitudeFeet = b.optNum(d, 'altitude_feet', what: what);
  if (d['phg'] is Map) {
    final p = _asMap(d['phg']);
    o.phg = Phg(
      power: b.optNum(p, 'power', what: 'phg') ?? 0,
      height: b.optNum(p, 'height', what: 'phg') ?? 0,
      gain: b.optNum(p, 'gain', what: 'phg') ?? 0,
      directivity: b.optNum(p, 'directivity', what: 'phg') ?? 0,
      beaconsPerHour: b.optNum(p, 'beacons_per_hour', what: 'phg'),
    );
  }
  o.rangeMiles = b.optNum(d, 'range_miles', what: what);
  if (d['dfs'] is Map) {
    final x = _asMap(d['dfs']);
    o.dfs = Dfs(
      strength: b.optNum(x, 'strength', what: 'dfs') ?? 0,
      height: b.optNum(x, 'height', what: 'dfs') ?? 0,
      gain: b.optNum(x, 'gain', what: 'dfs') ?? 0,
      directivity: b.optNum(x, 'directivity', what: 'dfs') ?? 0,
    );
  }
  if (d['area'] is Map) {
    final a = _asMap(d['area']);
    o.area = AreaObject(
      shape: a['shape']?.toString() ?? '',
      color: a['color']?.toString() ?? '',
      latOffset: b.optNum(a, 'lat_offset', what: 'area') ?? 0,
      lonOffset: b.optNum(a, 'lon_offset', what: 'area') ?? 0,
      corridorWidthMiles: b.optNum(a, 'corridor_width_miles', what: 'area'),
    );
  }
  if (d['df_bearing'] is Map) {
    final x = _asMap(d['df_bearing']);
    o.dfBearing = DfBearing(
      bearingDegrees: b.optNum(x, 'bearing_degrees', what: 'df_bearing') ?? 0,
      number: b.optNum(x, 'number', what: 'df_bearing') ?? 0,
      range: b.optNum(x, 'range', what: 'df_bearing') ?? 0,
      quality: b.optNum(x, 'quality', what: 'df_bearing') ?? 0,
    );
  }
  if (d['storm'] is Map) {
    final s = _asMap(d['storm']);
    o.storm = Storm(
      type: s['type']?.toString() ?? '',
      sustainedWindKnots: b.optNum(s, 'sustained_wind_knots', what: 'storm'),
      gustKnots: b.optNum(s, 'gust_knots', what: 'storm'),
      centralPressureMbar: b.optNum(s, 'central_pressure_mbar', what: 'storm'),
      hurricaneRadiusNm: b.optNum(s, 'hurricane_radius_nm', what: 'storm'),
      tropicalStormRadiusNm: b.optNum(s, 'tropical_storm_radius_nm', what: 'storm'),
      wholeGaleRadiusNm: b.optNum(s, 'whole_gale_radius_nm', what: 'storm'),
    );
  }
  if (d['dao'] is Map) {
    final x = _asMap(d['dao']);
    o.dao = Dao(datum: x['datum']?.toString() ?? '', precision: x['precision']?.toString() ?? '');
  }
  if (d['telemetry'] is Map) {
    final t = _asMap(d['telemetry']);
    final analogRaw = t['analog'];
    final analog = <num>[];
    if (analogRaw is List) {
      for (final v in analogRaw) {
        if (v is num) {
          analog.add(v);
        } else {
          b.faults.add(const ShapeFault('not-a-number', 'telemetry: an analog value is not a number'));
          analog.add(0);
        }
      }
    } else if (analogRaw != null) {
      b.faults.add(const ShapeFault('malformed', 'telemetry: analog is not an array'));
    }
    o.telemetry = CommentTelemetry(
      sequence: b.optNum(t, 'sequence', what: 'telemetry') ?? 0,
      analog: analog,
      digital: b.optNum(t, 'digital', what: 'telemetry'),
    );
  }
  if (d['frequency'] is Map) {
    final f = _asMap(d['frequency']);
    o.frequency = VoiceFrequency(
      mhz: b.optNum(f, 'mhz', what: 'frequency') ?? 0,
      tone: b.optStr(f, 'tone', what: 'frequency'),
      toneValue: b.optNum(f, 'tone_value', what: 'frequency'),
      offsetKhz: b.optNum(f, 'offset_khz', what: 'frequency'),
      range: b.optNum(f, 'range', what: 'frequency'),
      rangeKm: f['range_km'] == true,
      narrow: f['narrow'] == true,
      tenKhzResolution: f['ten_khz_resolution'] == true,
    );
  }
  if (d['weather'] is Map) o.weather = _weatherFrom(_asMap(d['weather']), b.faults);
  o.signpost = b.optStr(d, 'signpost', what: what);
  o.comment = b.optStr(d, 'comment', what: what);
}

final Map<String, Set<String>> _allowedKeys = {
  'position': {
    'type',
    'timestamp',
    'messaging',
    'latitude',
    'longitude',
    'ambiguity',
    'symbol',
    'compressed',
    'compression',
    'course_degrees',
    'speed_knots',
    'altitude_feet',
    'phg',
    'range_miles',
    'dfs',
    'area',
    'df_bearing',
    'storm',
    'dao',
    'telemetry',
    'frequency',
    'weather',
    'signpost',
    'comment',
  },
  'mic-e': {
    'type',
    'mic_e_message',
    'old_data',
    'type_code',
    'device_suffix',
    'locator',
    'legacy_telemetry',
    'destination_ssid',
    'latitude',
    'longitude',
    'ambiguity',
    'symbol',
    'compressed',
    'compression',
    'course_degrees',
    'speed_knots',
    'altitude_feet',
    'phg',
    'range_miles',
    'dfs',
    'area',
    'df_bearing',
    'storm',
    'dao',
    'telemetry',
    'frequency',
    'weather',
    'signpost',
    'comment',
  },
  'object': {
    'type',
    'name',
    'killed',
    'timestamp',
    'latitude',
    'longitude',
    'ambiguity',
    'symbol',
    'compressed',
    'compression',
    'course_degrees',
    'speed_knots',
    'altitude_feet',
    'phg',
    'range_miles',
    'dfs',
    'area',
    'df_bearing',
    'storm',
    'dao',
    'telemetry',
    'frequency',
    'weather',
    'signpost',
    'comment',
  },
  'item': {
    'type',
    'name',
    'killed',
    'latitude',
    'longitude',
    'ambiguity',
    'symbol',
    'compressed',
    'compression',
    'course_degrees',
    'speed_knots',
    'altitude_feet',
    'phg',
    'range_miles',
    'dfs',
    'area',
    'df_bearing',
    'storm',
    'dao',
    'telemetry',
    'frequency',
    'weather',
    'signpost',
    'comment',
  },
  'message': {'type', 'addressee', 'text', 'message_id', 'reply_ack'},
  'ack': {'type', 'addressee', 'acked_id', 'message_id', 'reply_ack'},
  'reject': {'type', 'addressee', 'rejected_id', 'message_id', 'reply_ack'},
  'bulletin': {'type', 'addressee', 'text', 'message_id'},
  'nws-bulletin': {'type', 'addressee', 'text', 'message_id'},
  'telemetry-names': {'type', 'addressee', 'names', 'message_id'},
  'telemetry-units': {'type', 'addressee', 'units', 'message_id'},
  'telemetry-coefficients': {'type', 'addressee', 'coefficients', 'message_id'},
  'telemetry-bits': {'type', 'addressee', 'bits', 'project', 'message_id'},
  'directed-query': {'type', 'addressee', 'query_type', 'target'},
  'status': {'type', 'timestamp', 'locator', 'symbol', 'beam', 'text'},
  'telemetry': {'type', 'sequence', 'analog', 'bits', 'comment'},
  'weather': {'type', 'timestamp', 'weather', 'comment'},
  'raw-weather': {'type', 'format', 'data'},
  'nmea': {
    'type',
    'sentence',
    'has_checksum',
    'latitude',
    'longitude',
    'fix',
    'course_degrees',
    'speed_knots',
    'altitude_m',
    'time',
    'waypoint',
    'comment',
  },
  'maidenhead-beacon': {'type', 'locator', 'comment'},
  'query': {'type', 'query_type', 'footprint'},
  'capabilities': {'type', 'capabilities'},
  'third-party': {'type', 'packet'},
  'user-defined': {'type', 'user_id', 'packet_type', 'data'},
  'test': {'type', 'data'},
  'agrelo-df': {'type', 'bearing_degrees', 'quality'},
  'unrecognized': {'type', 'reason'},
};

void _setStray(AprsData data, Map<String, dynamic> raw) {
  final allowed = _allowedKeys[data.type];
  if (allowed == null) return;
  for (final k in raw.keys) {
    if (!allowed.contains(k)) data.strayFields.add(k);
  }
}

/// Data from the neutral form.
AprsData fromNeutralData(Map<String, dynamic> d) {
  final chain = <Map<String, dynamic>>[];
  var level = d;
  while (level['type'] == 'third-party') {
    final p = _asMap(level['packet']);
    chain.add(p);
    final inner = p['data'];
    level = inner is Map ? inner.cast<String, dynamic>() : <String, dynamic>{'type': 'unrecognized', 'reason': 'empty'};
  }
  var o = _fromNeutralLevel(_asMap(_withoutAbsent(level)));
  for (var i = chain.length - 1; i >= 0; i--) {
    final p = chain[i];
    final pathRaw = p['path'];
    final path = <PathEntry>[];
    if (pathRaw is List) {
      for (final e in pathRaw) {
        final s = e.toString();
        if (s.endsWith('*')) {
          path.add(PathEntry(s.substring(0, s.length - 1), true));
        } else {
          path.add(PathEntry(s, false));
        }
      }
    }
    final diagsRaw = p['diagnostics'];
    final diags = <Diagnostic>[];
    if (diagsRaw is List) {
      for (final x in diagsRaw) {
        diags.add(_diagnosticFrom(x.toString()));
      }
    }
    final packet = AprsPacket(
      source: p['source']?.toString() ?? '',
      destination: p['destination']?.toString() ?? '',
      path: path,
      information: Uint8List(0),
      data: o,
      diagnostics: diags,
    );
    o = ThirdParty(packet);
  }
  return o;
}

AprsData _fromNeutralLevel(Map<String, dynamic> d) {
  final faults = <ShapeFault>[];
  final b = _ShapeBuilder(faults);
  final type = d['type']?.toString() ?? '';
  AprsData data;
  switch (type) {
    case 'position':
      final p = PositionReport();
      if (d['timestamp'] != null) p.timestamp = _timestampFrom(d['timestamp']);
      if (d['messaging'] == true) p.messaging = true;
      _positionedFrom(p, d, b, type);
      data = p;
      break;
    case 'mic-e':
      final m = MicEReport();
      m.micEMessage = b.reqStr(d, 'mic_e_message', type, standIn: 'off-duty');
      if (d['old_data'] == true) {
        m.oldData = true;
      }
      m.typeCode = b.optStr(d, 'type_code', what: type);
      m.deviceSuffix = b.optStr(d, 'device_suffix', what: type);
      m.locator = b.optStr(d, 'locator', what: type);
      if (d['legacy_telemetry'] is List) {
        m.legacyTelemetry = [for (final x in d['legacy_telemetry'] as List) x is num ? x : 0];
      }
      m.destinationSsid = b.optNum(d, 'destination_ssid', what: type);
      _positionedFrom(m, d, b, type);
      data = m;
      break;
    case 'object':
      final r = ObjectReport();
      r.name = b.reqStr(d, 'name', type, text: true);
      if (d['killed'] == true) {
        r.killed = true;
      }
      if (d['timestamp'] != null) r.timestamp = _timestampFrom(d['timestamp']);
      _positionedFrom(r, d, b, type);
      data = r;
      break;
    case 'item':
      final r = ItemReport();
      r.name = b.reqStr(d, 'name', type, text: true);
      if (d['killed'] == true) {
        r.killed = true;
      }
      _positionedFrom(r, d, b, type);
      data = r;
      break;
    case 'message':
      data = Message(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        text: b.reqStr(d, 'text', type, text: true),
        messageId: b.optStr(d, 'message_id', what: type),
        replyAck: b.optStr(d, 'reply_ack', what: type),
      );
      break;
    case 'ack':
      data = Ack(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        ackedId: b.reqStr(d, 'acked_id', type, text: true),
        replyAck: b.optStr(d, 'reply_ack', what: type),
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'reject':
      data = Reject(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        rejectedId: b.reqStr(d, 'rejected_id', type, text: true),
        replyAck: b.optStr(d, 'reply_ack', what: type),
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'bulletin':
      data = Bulletin(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        text: b.reqStr(d, 'text', type, text: true),
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'nws-bulletin':
      data = NwsBulletin(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        text: b.reqStr(d, 'text', type, text: true),
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'telemetry-names':
      final listRaw = ((d['names'] is List) ? d['names'] as List : const []);
      data = TelemetryNames(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        names: [for (final x in listRaw) x?.toString() ?? ''],
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'telemetry-units':
      final listRaw = ((d['units'] is List) ? d['units'] as List : const []);
      data = TelemetryUnits(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        units: [for (final x in listRaw) x?.toString() ?? ''],
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'telemetry-coefficients':
      final listRaw = ((d['coefficients'] is List) ? d['coefficients'] as List : const []);
      data = TelemetryCoefficients(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        coefficients: [for (final x in listRaw) x is num ? x : 0],
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'telemetry-bits':
      data = TelemetryBits(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        bits: b.reqStr(d, 'bits', type, text: true),
        project: b.optStr(d, 'project', what: type),
        messageId: b.optStr(d, 'message_id', what: type),
      );
      break;
    case 'directed-query':
      data = DirectedQuery(
        addressee: b.reqStr(d, 'addressee', type, text: true),
        queryType: b.reqStr(d, 'query_type', type, text: true),
        target: b.optStr(d, 'target', what: type),
      );
      break;
    case 'status':
      final st = StatusReport();
      if (d['timestamp'] != null) st.timestamp = _timestampFrom(d['timestamp']);
      st.locator = b.optStr(d, 'locator', what: type);
      if (d['symbol'] != null) st.symbol = _symbolFrom(d['symbol']);
      if (d['beam'] is Map) {
        final x = _asMap(d['beam']);
        st.beam = BeamHeading(
          headingCode: x['heading_code']?.toString() ?? '',
          powerCode: x['power_code']?.toString() ?? '',
        );
      }
      st.text = b.optStr(d, 'text', what: type);
      data = st;
      break;
    case 'telemetry':
      final seq = b.reqStr(d, 'sequence', type, standIn: '000');
      final analogRaw = ((d['analog'] is List) ? d['analog'] as List : const []);
      final analog = <num?>[];
      for (final x in analogRaw) {
        if (x == null) {
          analog.add(null);
        } else if (x is num) {
          analog.add(x);
        } else {
          faults.add(const ShapeFault('not-a-number', 'telemetry: an analog value is not a number'));
          analog.add(0);
        }
      }
      final tr = TelemetryReport(
        sequence: d['sequence'] == null ? null : seq,
        analog: analog,
        bits: b.optStr(d, 'bits', what: type),
        comment: b.optStr(d, 'comment', what: type),
      );
      data = tr;
      break;
    case 'weather':
      final wRaw = d['weather'];
      Weather w;
      if (wRaw is Map) {
        w = _weatherFrom(wRaw.cast<String, dynamic>(), faults);
      } else {
        if (wRaw == null) {
          faults.add(const ShapeFault('missing-field', 'weather needs weather'));
        } else {
          faults.add(const ShapeFault('malformed', 'weather: weather is not an object'));
        }
        w = Weather();
      }
      final wr = WeatherReport(
        timestamp: d['timestamp'] != null ? _timestampFrom(d['timestamp']) : null,
        weather: w,
        comment: b.optStr(d, 'comment', what: type),
      );
      data = wr;
      break;
    case 'raw-weather':
      data = RawWeather(
        format: b.reqStr(d, 'format', type, standIn: 'peet-bros-hash'),
        data: b.optStr(d, 'data', what: type),
      );
      break;
    case 'nmea':
      data = NmeaSentence(
        sentence: b.reqStr(d, 'sentence', type, text: true),
        hasChecksum: d['has_checksum'] == true,
        latitude: b.optNum(d, 'latitude', what: type),
        longitude: b.optNum(d, 'longitude', what: type),
        fix: b.optStr(d, 'fix', what: type),
        courseDegrees: b.optNum(d, 'course_degrees', what: type),
        speedKnots: b.optNum(d, 'speed_knots', what: type),
        altitudeM: b.optNum(d, 'altitude_m', what: type),
        time: b.optStr(d, 'time', what: type),
        waypoint: b.optStr(d, 'waypoint', what: type),
        comment: b.optStr(d, 'comment', what: type),
      );
      break;
    case 'maidenhead-beacon':
      data = MaidenheadBeacon(
        locator: b.reqStr(d, 'locator', type, text: true),
        comment: b.optStr(d, 'comment', what: type),
      );
      break;
    case 'query':
      QueryFootprint? fp;
      if (d['footprint'] is Map) {
        final f = _asMap(d['footprint']);
        fp = QueryFootprint(
          latitude: b.optNum(f, 'latitude', what: 'footprint') ?? 0,
          longitude: b.optNum(f, 'longitude', what: 'footprint') ?? 0,
          radiusMiles: b.optNum(f, 'radius_miles', what: 'footprint') ?? 0,
        );
      }
      data = Query(
        queryType: b.reqStr(d, 'query_type', type, text: true),
        footprint: fp,
      );
      break;
    case 'capabilities':
      final capsRaw = ((d['capabilities'] is List) ? d['capabilities'] as List : const []);
      final caps = <List<String>>[];
      for (final c in capsRaw) {
        if (c is List) {
          caps.add([for (final x in c) x?.toString() ?? '']);
        } else {
          faults.add(const ShapeFault('malformed', 'capabilities: an item is not an array'));
        }
      }
      data = Capabilities(capabilities: caps);
      break;
    case 'third-party':
      // Handled in fromNeutralData; a bare level here has no packet yet.
      final p = d['packet'];
      if (p is! Map) {
        faults.add(const ShapeFault('missing-field', 'third-party needs packet'));
        data = ThirdParty(AprsPacket(
          source: '',
          destination: '',
          information: Uint8List(0),
          data: Unrecognized('empty'),
        ));
      } else {
        final pm = p.cast<String, dynamic>();
        faults.add(const ShapeFault('missing-field', 'a third-party packet needs its fields'));
        data = ThirdParty(AprsPacket(
          source: pm['source']?.toString() ?? '',
          destination: pm['destination']?.toString() ?? '',
          information: Uint8List(0),
          data: Unrecognized('empty'),
        ));
      }
      break;
    case 'user-defined':
      data = UserDefined(
        userId: b.reqStr(d, 'user_id', type, standIn: 'X'),
        packetType: b.reqStr(d, 'packet_type', type, standIn: 'X'),
        data: b.optStr(d, 'data', what: type),
      );
      break;
    case 'test':
      data = TestData(data: b.optStr(d, 'data', what: type));
      break;
    case 'agrelo-df':
      data = AgreloDf(
        bearingDegrees: b.reqNum(d, 'bearing_degrees', type, standIn: 0)!,
        quality: b.reqNum(d, 'quality', type, standIn: 0)!,
      );
      break;
    case 'unrecognized':
      data = Unrecognized(d['reason']?.toString() ?? 'malformed');
      break;
    default:
      data = Unrecognized('malformed');
      faults.add(ShapeFault('not-encodable', 'there is no data of type $type'));
      break;
  }
  data.shapeFaults.addAll(faults);
  _setStray(data, d);
  return data;
}

Diagnostic _diagnosticFrom(String text) {
  final colon = text.indexOf(':');
  if (colon < 0) return Diagnostic('error', text, diagnosticMeanings[text] ?? text);
  return diagnostic(text.substring(0, colon), text.substring(colon + 1));
}
