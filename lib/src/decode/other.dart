// Status reports, telemetry reports, queries, capabilities, NMEA, raw weather, user-defined and
// test data, Agrelo DF, Maidenhead beacons.

import '../types.dart';
import 'context.dart';
import 'positioned.dart';

final RegExp LOCATOR6 = RegExp(r'^[A-Ra-r]{2}[0-9]{2}[A-Xa-x]{2}');
final RegExp LOCATOR4 = RegExp(r'^[A-Ra-r]{2}[0-9]{2}');

String? _charAt(String s, int i) => i >= 0 && i < s.length ? s[i] : null;

String _slice(String s, int start, [int? end]) {
  final a = start < 0 ? 0 : (start > s.length ? s.length : start);
  final b = end == null ? s.length : (end < a ? a : (end > s.length ? s.length : end));
  return s.substring(a, b);
}

String? _fieldAt(List<String> fields, int i) => i >= 0 && i < fields.length ? fields[i] : null;

bool printableCode(String? c) {
  if (c == null || c.isEmpty) return false;
  final v = c.codeUnitAt(0);
  return v >= 0x21 && v <= 0x7e;
}

/// `>`: a status report.
StatusReport decodeStatus(DecodeContext ctx, String s) {
  var body = s.substring(1);
  final out = StatusReport();
  final ts = RegExp(r'^([0-9]{2})([0-9]{2})([0-9]{2})z').firstMatch(body);
  if (ts != null) {
    final timestamp = AprsTimestamp(
      'dhm-zulu',
      day: int.parse(ts.group(1)!),
      hour: int.parse(ts.group(2)!),
      minute: int.parse(ts.group(3)!),
    );
    if (!timestampValid(timestamp)) ctx.tolerate('invalid-timestamp');
    out.timestamp = timestamp;
    body = body.substring(7);
  } else {
    var locatorLength = 0;
    if (LOCATOR6.hasMatch(body)) {
      if (isSymbolTable(_charAt(body, 6)) && printableCode(_charAt(body, 7))) locatorLength = 6;
    } else if (LOCATOR4.hasMatch(body) && isSymbolTable(_charAt(body, 4)) && printableCode(_charAt(body, 5))) {
      locatorLength = 4;
    }
    if (locatorLength > 0) {
      out.locator = body.substring(0, locatorLength).toUpperCase();
      out.symbol = AprsSymbol(_charAt(body, locatorLength)!, _charAt(body, locatorLength + 1)!);
      body = body.substring(locatorLength + 2);
      if (body.isNotEmpty) {
        if (body[0] == ' ') {
          body = body.substring(1);
        } else {
          ctx.tolerate('missing-space-after-locator');
        }
      }
    }
  }
  // The ERP codes run 1-9, : to @, then A-K; there is no 0 (APRS12c ch. 16).
  final beam = RegExp(r'\^([0-9A-Z])([1-9:;<=>?@A-K])$').firstMatch(body);
  if (beam != null) {
    out.beam = BeamHeading(headingCode: beam.group(1)!, powerCode: beam.group(2)!);
    body = body.substring(0, beam.start);
  }
  if (body.isNotEmpty) {
    final text = ctx.text(body);
    if (text.isNotEmpty) out.text = text;
  }
  return out;
}

final RegExp TELEMETRY_VALUE_RE = RegExp(r'^-?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$');

/// `T`: a telemetry report.
TelemetryReport decodeTelemetry(DecodeContext ctx, String s) {
  if (!s.startsWith('T#')) ctx.fail('invalid-telemetry');
  int j;
  String sequence;
  if (s.startsWith('MIC', 2)) {
    sequence = 'MIC';
    j = 5;
    if (_charAt(s, j) == ',') j++;
  } else {
    final m = RegExp(r'^([A-Za-z0-9]+),').firstMatch(_slice(s, 2));
    if (m == null) ctx.fail('invalid-telemetry');
    sequence = m.group(1)!;
    j = 2 + m.group(0)!.length;
  }
  final analog = <num?>[];
  final analogText = <String?>[];
  var ended = false;
  while (analog.length < 5) {
    final comma = s.indexOf(',', j);
    final end = comma < 0 ? s.length : comma;
    final v = _slice(s, j, end);
    if (v.isEmpty) {
      analog.add(null);
      analogText.add(null);
    } else if (TELEMETRY_VALUE_RE.hasMatch(v)) {
      final value = double.parse(v);
      if (!value.isFinite) ctx.fail('invalid-telemetry');
      analog.add(value);
      analogText.add(v);
    } else {
      ctx.fail('invalid-telemetry');
    }
    if (comma < 0) {
      ended = true;
      j = s.length;
      break;
    }
    j = comma + 1;
  }
  final out = TelemetryReport(sequence: sequence, analog: analog, analogText: analogText);
  if (analog.length < 5 || ended) {
    ctx.tolerate('invalid-telemetry');
    return out;
  }
  final bits = _slice(s, j, j + 8);
  if (!RegExp(r'^[01]{8}$').hasMatch(bits)) {
    ctx.tolerate('invalid-telemetry');
    final rest = _slice(s, j);
    if (rest.isNotEmpty) out.comment = ctx.text(rest);
    return out;
  }
  out.bits = bits;
  final comment = _slice(s, j + 8);
  if (comment.isNotEmpty) out.comment = ctx.text(comment);
  return out;
}

const String FOOTPRINT_NUMBER = r'[0-9]+(?:\.[0-9]*)?|\.[0-9]+';
const String FOOTPRINT_VALUE = '( ?(?:$FOOTPRINT_NUMBER)|-(?:$FOOTPRINT_NUMBER))';
final RegExp FOOTPRINT_RE = RegExp('^$FOOTPRINT_VALUE,$FOOTPRINT_VALUE,([0-9]{4})\$');

/// `?`: a general query.
Query decodeQuery(DecodeContext ctx, String s) {
  final m = RegExp(r'^\?([A-Z]+)\?(.*)$', dotAll: true).firstMatch(s);
  if (m == null) ctx.fail('invalid-general-query');
  final out = Query(queryType: m.group(1)!);
  final rest = m.group(2)!;
  if (rest.isNotEmpty) {
    // Decimal degrees, each a number as a telemetry value is (`-.1715`), a positive one with or
    // without a leading space, and a 4-digit radius.
    final f = FOOTPRINT_RE.firstMatch(rest);
    if (f == null) ctx.fail('invalid-general-query');
    final latitude = double.parse(f.group(1)!);
    final longitude = double.parse(f.group(2)!);
    // A footprint is a real place (vectors interpretations.md).
    if (latitude.abs() > 90 || longitude.abs() > 180) ctx.fail('invalid-general-query');
    out.footprint = QueryFootprint(
      latitude: latitude,
      longitude: longitude,
      radiusMiles: double.parse(f.group(3)!),
      latitudeText: f.group(1)!,
      longitudeText: f.group(2)!,
    );
  }
  return out;
}

/// Drops U+0020 spaces, and no other character, from both ends.
String trimSpaces(String text) {
  var a = 0;
  var b = text.length;
  while (a < b && text[a] == ' ') {
    a++;
  }
  while (b > a && text[b - 1] == ' ') {
    b--;
  }
  return text.substring(a, b);
}

/// `<`: station capabilities.
Capabilities decodeCapabilities(DecodeContext ctx, String s) {
  final text = ctx.text(s.substring(1), false);
  var controlInValue = false;
  final capabilities = <List<String>>[];
  var freeText = false;
  for (final raw in text.split(',')) {
    // Spaces around an item, a token or a value are padding; nothing else is (vectors
    // interpretations.md, "Station capabilities: items, tokens and values").
    final item = trimSpaces(raw);
    if (item.isEmpty) continue; // empty items are skipped
    final eq = item.indexOf('=');
    final token = eq < 0 ? item : trimSpaces(item.substring(0, eq));
    final value = eq < 0 ? null : trimSpaces(item.substring(eq + 1));
    if (token.isEmpty || token.contains(' ') || CONTROL_RE.hasMatch(token)) freeText = true;
    if (value != null && CONTROL_RE.hasMatch(value)) {
      freeText = true;
      controlInValue = true;
    }
    capabilities.add(value == null ? [token] : [token, value]);
  }
  if (capabilities.isEmpty) ctx.fail('invalid-capabilities');
  if (freeText) ctx.tolerate('free-text-capabilities');
  if (controlInValue) ctx.tolerate('control-character-in-text');
  return Capabilities(capabilities: capabilities);
}

/// A coordinate: at least three digits before an optional `.` and fraction, the last two minutes.
num? nmeaDegrees(String? value, String? hemisphere, int limit) {
  if (value == null || hemisphere == null) return null;
  final m = RegExp(r'^([0-9]+)([0-9]{2}(?:\.[0-9]*)?)$').firstMatch(value);
  if (m == null) return null;
  final degrees = double.parse(m.group(1)!);
  final minutes = double.parse(m.group(2)!);
  if (minutes >= 60) return null;
  final v = degrees + minutes / 60;
  if (v > limit) return null;
  if (hemisphere == (limit == 90 ? 'S' : 'W')) return v == 0 ? 0 : -v;
  if (hemisphere == (limit == 90 ? 'N' : 'E')) return v;
  return null;
}

/// `hhmmss` with an optional fraction, as `HH:MM:SS` and the fraction as sent, less trailing zeros.
String? nmeaTime(String? value) {
  if (value == null) return null;
  final m = RegExp(r'^([0-9]{2})([0-9]{2})([0-9]{2})(?:\.([0-9]*))?$').firstMatch(value);
  if (m == null) return null;
  if (int.parse(m.group(1)!) > 23 || int.parse(m.group(2)!) > 59 || int.parse(m.group(3)!) > 59) return null;
  var t = '${m.group(1)}:${m.group(2)}:${m.group(3)}';
  final fraction = (m.group(4) ?? '').replaceAll(RegExp(r'0+$'), '');
  if (fraction.isNotEmpty) t += '.$fraction';
  return t;
}

/// An optional `-`, then digits with an optional `.` and fraction. NMEA 0183 makes leading zeros
/// optional, so a number may start with its decimal point (`.30`).
double? nmeaNumber(String? value) {
  if (value == null || !RegExp(r'^-?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)$').hasMatch(value)) return null;
  final number = double.parse(value);
  return number.isFinite ? number : null;
}

final RegExp NMEA_ADDRESS_RE = RegExp(r'^(?:[A-Z0-9]{5}|P[A-Z0-9]{3,})$');

/// An NMEA 0183 sentence taken apart.
class NmeaParts {
  /// The sentence, up to and including any `*hh` checksum.
  final String sentence;

  /// The comma-separated fields before any checksum, the address field first.
  final List<String> fields;

  /// Whether the sentence has a checksum.
  final bool hasChecksum;

  /// Whether the checksum matches; true when there is none.
  final bool checksumOk;

  /// Whatever follows the checksum.
  final String rest;

  NmeaParts({
    required this.sentence,
    required this.fields,
    required this.hasChecksum,
    required this.checksumOk,
    required this.rest,
  });
}

/// Takes the text after `$` apart as an NMEA 0183 sentence (vectors interpretations.md, "What $
/// text is an NMEA sentence"): printable ASCII, an address field of five upper-case letters or
/// digits (or `P` and three or more), at least one field, no `$`, and no `*` but the one that
/// starts a checksum of two hex digits, which ends the sentence. `null` when it is not one.
NmeaParts? splitNmea(String text) {
  final star = text.indexOf('*');
  final hasChecksum = star >= 0;
  if (hasChecksum && !RegExp(r'^[0-9A-Fa-f]{2}$').hasMatch(_slice(text, star + 1, star + 3))) return null;
  final body = hasChecksum ? text.substring(0, star) : text;
  if (!RegExp(r'^[\x20-\x7e]*$').hasMatch(body) || body.contains(r'$')) return null;
  final fields = body.split(',');
  if (fields.length < 2 || !NMEA_ADDRESS_RE.hasMatch(fields[0])) return null;
  final end = hasChecksum ? star + 3 : text.length;
  var checksumOk = true;
  if (hasChecksum) {
    var x = 0;
    for (var k = 0; k < body.length; k++) {
      x ^= body.codeUnitAt(k);
    }
    checksumOk = x == int.parse(text.substring(star + 1, star + 3), radix: 16);
  }
  return NmeaParts(
    sentence: text.substring(0, end),
    fields: fields,
    hasChecksum: hasChecksum,
    checksumOk: checksumOk,
    rest: text.substring(end),
  );
}

/// `$`: raw NMEA, or Ultimeter raw weather (`$ULTW`).
AprsData decodeDollar(DecodeContext ctx, String s) {
  if (s.startsWith(r'$ULTW')) return decodeRawWeather(ctx, s.substring(5), 'ultimeter-packet');
  ctx.info('obsolete-format');
  // The structure is checked before the checksum.
  final parts = splitNmea(s.substring(1));
  if (parts == null) return ctx.fail('invalid-nmea');
  if (!parts.checksumOk) return ctx.fail('nmea-checksum-mismatch');
  final f = parts.fields;
  final out = NmeaSentence(sentence: parts.sentence);
  if (parts.hasChecksum) out.hasChecksum = true;
  // A position needs both coordinates.
  void position(int lat, int lon) {
    final latitude = nmeaDegrees(_fieldAt(f, lat), _fieldAt(f, lat + 1), 90);
    final longitude = nmeaDegrees(_fieldAt(f, lon), _fieldAt(f, lon + 1), 180);
    if (latitude == null || longitude == null) return;
    out.latitude = latitude;
    out.longitude = longitude;
  }

  // Only an approved address (five characters, not P) has a sentence formatter.
  final address = f[0];
  final formatter = address.length == 5 && address[0] != 'P' ? address.substring(2) : '';
  switch (formatter) {
    case 'GGA':
      position(2, 4);
      final fix = _fieldAt(f, 6);
      if (fix != null && RegExp(r'^[0-9]$').hasMatch(fix)) out.fix = fix == '0' ? 'invalid' : 'valid';
      final altitude = nmeaNumber(_fieldAt(f, 9));
      if (altitude != null) out.altitudeM = altitude;
      final time = nmeaTime(_fieldAt(f, 1));
      if (time != null) out.time = time;
      break;
    case 'GLL':
      position(1, 3);
      final time = nmeaTime(_fieldAt(f, 5));
      if (time != null) out.time = time;
      if (_fieldAt(f, 6) == 'A') {
        out.fix = 'valid';
      } else if (_fieldAt(f, 6) == 'V') {
        out.fix = 'invalid';
      }
      break;
    case 'RMC':
      final time = nmeaTime(_fieldAt(f, 1));
      if (time != null) out.time = time;
      if (_fieldAt(f, 2) == 'A') {
        out.fix = 'valid';
      } else if (_fieldAt(f, 2) == 'V') {
        out.fix = 'invalid';
      }
      position(3, 5);
      final speed = nmeaNumber(_fieldAt(f, 7));
      if (speed != null) out.speedKnots = speed;
      final course = nmeaNumber(_fieldAt(f, 8));
      if (course != null) out.courseDegrees = course;
      break;
    case 'VTG':
      final course = nmeaNumber(_fieldAt(f, 1));
      if (course != null) out.courseDegrees = course;
      final speed = nmeaNumber(_fieldAt(f, 5));
      if (speed != null) out.speedKnots = speed;
      break;
    case 'WPL':
      position(1, 3);
      final waypoint = _fieldAt(f, 5);
      if (waypoint != null && waypoint.isNotEmpty) out.waypoint = waypoint;
      break;
  }
  // Text after the checksum is a comment, kept as sent.
  if (parts.rest.isNotEmpty) out.comment = ctx.text(parts.rest);
  return out;
}

/// Raw weather station data, kept as text.
RawWeather decodeRawWeather(DecodeContext ctx, String data, String format) {
  ctx.info('obsolete-format');
  if (!RegExp(r'^[\x20-\x7e]*$').hasMatch(data)) ctx.fail('invalid-weather');
  return data.isNotEmpty ? RawWeather(format: format, data: data) : RawWeather(format: format);
}

/// `{`: user-defined data, kept as bytes.
UserDefined decodeUserDefined(DecodeContext ctx, String s) {
  if (s.length < 3) ctx.fail('invalid-user-defined');
  final data = s.substring(3);
  final out = UserDefined(userId: s[1], packetType: s[2]);
  if (data.isNotEmpty) out.data = data;
  return out;
}

/// `,`: invalid or test data.
TestData decodeTest(DecodeContext ctx, String s) {
  final data = ctx.text(s.substring(1), false);
  return data.isNotEmpty ? TestData(data: data) : TestData();
}

/// `%`: an Agrelo DFJr / MicroFinder report.
AgreloDf decodeAgrelo(DecodeContext ctx, String s) {
  // Exactly %, a bearing of 000 to 360, / and a quality digit (vectors interpretations.md).
  final m = RegExp(r'^%([0-9]{3})/([0-9])$').firstMatch(s);
  if (m == null || int.parse(m.group(1)!) > 360) return ctx.fail('invalid-agrelo-df');
  return AgreloDf(bearingDegrees: double.parse(m.group(1)!), quality: double.parse(m.group(2)!));
}

/// `[`: a Maidenhead locator beacon.
MaidenheadBeacon decodeMaidenhead(DecodeContext ctx, String s) {
  ctx.info('obsolete-format');
  final m = RegExp(r'^\[([A-Ra-r]{2}[0-9]{2}(?:[A-Xa-x]{2})?)\]').firstMatch(s);
  if (m == null) ctx.fail('invalid-locator');
  final out = MaidenheadBeacon(locator: m.group(1)!.toUpperCase());
  final rest = s.substring(m.group(0)!.length);
  if (rest.isNotEmpty) out.comment = ctx.text(rest);
  return out;
}
