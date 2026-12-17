// Position reports, objects, items, Mic-E reports and positionless weather reports.

import '../deviceid.dart';
import '../types.dart';
import 'context.dart';
import 'positioned.dart';

String? _charAt(String s, int i) => i >= 0 && i < s.length ? s[i] : null;

String _slice(String s, int start, [int? end]) {
  final a = start < 0 ? 0 : (start > s.length ? s.length : start);
  final b = end == null ? s.length : (end < a ? a : (end > s.length ? s.length : end));
  return s.substring(a, b);
}

num _jsNumber(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return 0;
  if (t == 'Infinity' || t == '+Infinity') return double.infinity;
  if (t == '-Infinity') return double.negativeInfinity;
  final v = num.tryParse(t);
  return v ?? double.nan;
}

/// `!`, `=`, `/`, `@`: a position report.
PositionReport decodePositionReport(DecodeContext ctx, String s) {
  final dti = s[0];
  final messaging = dti == '=' || dti == '@';
  var start = 1;
  AprsTimestamp? timestamp;
  if (dti == '/' || dti == '@') {
    timestamp = timestampAt(s, 1);
    if (timestamp != null) {
      if (!timestampValid(timestamp)) ctx.tolerate('invalid-timestamp');
      start = 8;
    } else if (s.length >= 9 &&
        'z/h'.contains(s[7]) &&
        RegExp(r'[0-9]').hasMatch(s[8]) &&
        positionDecodesAt(ctx, s, 8)) {
      // Garbled timestamp ending in a time indicator before an uncompressed position: read after it.
      ctx.tolerate('malformed-timestamp');
      start = 8;
    } else if (positionDecodesAt(ctx, s, 1)) {
      ctx.tolerate('malformed-timestamp');
      start = 1;
    } else if (positionDecodesAt(ctx, s, 8)) {
      ctx.tolerate('malformed-timestamp');
      start = 8;
    } else {
      ctx.fail('malformed-timestamp');
    }
  }
  final pos = parsePosition(ctx, s, start);
  final fields = decodeAfterPosition(ctx, s, start + pos.length, pos);
  final out = PositionReport(timestamp: timestamp, messaging: messaging);
  out.copyPositionedFrom(fields);
  return out;
}

/// `;`: an object report.
ObjectReport decodeObject(DecodeContext ctx, String s) {
  if (s.length < 11) ctx.fail('truncated');
  var marker = 10;
  if (s[10] != '*' && s[10] != '_') {
    marker = -1;
    for (var k = 1; k <= 9; k++) {
      if (s[k] == '*' || s[k] == '_') {
        marker = k;
        break;
      }
    }
    if (marker < 0) ctx.fail('invalid-object-name');
    ctx.tolerate('object-name-not-padded');
  }
  final name = s.substring(1, marker).replaceAll(RegExp(r' +$'), '');
  if (name.isEmpty || !RegExp(r'^[\x20-\x7e]+$').hasMatch(name)) ctx.fail('invalid-object-name');
  final killed = s[marker] == '_';
  var timestamp = timestampAt(s, marker + 1);
  int start;
  if (timestamp != null) {
    if (!timestampValid(timestamp)) ctx.tolerate('invalid-timestamp');
    start = marker + 8;
  } else {
    final seven = _slice(s, marker + 1, marker + 8);
    final looksLike = seven.length == 7 && (RegExp(r'^[0-9]{6}').hasMatch(seven) || 'z/h'.contains(seven[6]));
    if (looksLike && positionDecodesAt(ctx, s, marker + 8)) {
      ctx.tolerate('malformed-timestamp');
      start = marker + 8;
    } else {
      ctx.tolerate('object-without-timestamp');
      start = marker + 1;
    }
    timestamp = null;
  }
  final pos = parsePosition(ctx, s, start);
  final fields = decodeAfterPosition(ctx, s, start + pos.length, pos);
  final out = ObjectReport(name: name, killed: killed, timestamp: timestamp);
  out.copyPositionedFrom(fields);
  return out;
}

/// `)`: an item report.
ItemReport decodeItem(DecodeContext ctx, String s) {
  var marker = -1;
  for (var k = 4; k < s.length && k <= 10; k++) {
    if (s[k] == '!' || s[k] == '_') {
      marker = k;
      break;
    }
  }
  if (marker < 0) ctx.fail('invalid-item-name');
  final name = s.substring(1, marker);
  if (!RegExp(r'^[\x20-\x7e]{3,9}$').hasMatch(name)) ctx.fail('invalid-item-name');
  final killed = s[marker] == '_';
  final pos = parsePosition(ctx, s, marker + 1);
  final fields = decodeAfterPosition(ctx, s, marker + 1 + pos.length, pos);
  final out = ItemReport(name: name, killed: killed);
  out.copyPositionedFrom(fields);
  return out;
}

/// `_`: a positionless weather report.
WeatherReport decodePositionlessWeather(DecodeContext ctx, String s) {
  ctx.info('obsolete-format');
  final ts = _slice(s, 1, 9);
  if (!RegExp(r'^[0-9]{8}$').hasMatch(ts)) ctx.fail('invalid-timestamp');
  final timestamp = AprsTimestamp(
    'mdhm',
    month: int.parse(ts.substring(0, 2)),
    day: int.parse(ts.substring(2, 4)),
    hour: int.parse(ts.substring(4, 6)),
    minute: int.parse(ts.substring(6, 8)),
  );
  if (!timestampValid(timestamp)) ctx.tolerate('invalid-timestamp');
  final parsed = parsePositionlessWeather(ctx, s, 9);
  final out = WeatherReport(timestamp: timestamp, weather: parsed.weather);
  if (parsed.comment != null && parsed.comment!.isNotEmpty) out.comment = parsed.comment;
  return out;
}

// ---- Mic-E (APRS12c ch. 10)

const List<String> STANDARD_MESSAGES = [
  'emergency',
  'priority',
  'special',
  'committed',
  'returning',
  'in-service',
  'en-route',
  'off-duty',
];
const List<String> CUSTOM_MESSAGES = [
  'emergency',
  'custom6',
  'custom5',
  'custom4',
  'custom3',
  'custom2',
  'custom1',
  'custom0',
];

class _MicEDestination {
  final String digits;
  final int ambiguity;
  final String message;
  final bool north;
  final bool lonOffset;
  final bool west;
  final num ssid;

  _MicEDestination({
    required this.digits,
    required this.ambiguity,
    required this.message,
    required this.north,
    required this.lonOffset,
    required this.west,
    required this.ssid,
  });
}

_MicEDestination _decodeMicEDestination(DecodeContext ctx, String destination) {
  final dash = destination.indexOf('-');
  final call = dash >= 0 ? destination.substring(0, dash) : destination;
  final ssid = dash >= 0 ? _jsNumber(destination.substring(dash + 1)) : 0;
  if (call.length != 6) ctx.fail('invalid-mic-e-destination');
  final digits = StringBuffer();
  final kinds = <String>[];
  final flags = <bool>[];
  for (var k = 0; k < 6; k++) {
    final c = call[k];
    if (c.compareTo('0') >= 0 && c.compareTo('9') <= 0) {
      digits.write(c);
      kinds.add('zero');
      flags.add(false);
    } else if (k < 3 && c.compareTo('A') >= 0 && c.compareTo('J') <= 0) {
      digits.writeCharCode(c.codeUnitAt(0) - 17);
      kinds.add('custom');
      flags.add(false);
    } else if (k < 3 && c == 'K') {
      digits.write(' ');
      kinds.add('custom');
      flags.add(false);
    } else if (c == 'L') {
      digits.write(' ');
      kinds.add('zero');
      flags.add(false);
    } else if (c.compareTo('P') >= 0 && c.compareTo('Y') <= 0) {
      digits.writeCharCode(c.codeUnitAt(0) - 32);
      kinds.add('std');
      flags.add(true);
    } else if (c == 'Z') {
      digits.write(' ');
      kinds.add('std');
      flags.add(true);
    } else {
      ctx.fail('invalid-mic-e-destination');
    }
  }
  final d = digits.toString();
  // Ambiguity: trailing blanks in the latitude digits (minutes and hundredths only).
  var ambiguity = 0;
  for (var k = 5; k >= 2 && d[k] == ' '; k--) {
    ambiguity++;
  }
  for (var k = 0; k < 6 - ambiguity; k++) {
    if (!isDigit(d[k])) ctx.fail('invalid-mic-e-destination');
  }
  int digit(String c) => c == ' ' ? 0 : c.codeUnitAt(0) - 48;
  final degrees = digit(d[0]) * 10 + digit(d[1]);
  final minutes = digit(d[2]) * 10 + digit(d[3]) + (digit(d[4]) * 10 + digit(d[5])) / 100;
  // The latitude reported is the centre of the ambiguity box, so 90 degrees with blanked minutes
  // (centred on 90 degrees 30 minutes, say) is past the pole.
  final centre = _micEMinutes(digit(d[2]), digit(d[3]), digit(d[4]) * 10 + digit(d[5]), ambiguity);
  if (minutes >= 60 || degrees > 90 || (degrees == 90 && (minutes > 0 || centre > 0))) {
    ctx.fail('invalid-mic-e-destination');
  }
  final bits = kinds.sublist(0, 3);
  final hasStd = bits.contains('std');
  final hasCustom = bits.contains('custom');
  final index = (bits[0] != 'zero' ? 4 : 0) + (bits[1] != 'zero' ? 2 : 0) + (bits[2] != 'zero' ? 1 : 0);
  final message = hasStd && hasCustom
      ? 'unknown'
      : hasCustom
          ? CUSTOM_MESSAGES[index]
          : STANDARD_MESSAGES[index];
  return _MicEDestination(
    digits: d,
    ambiguity: ambiguity,
    message: message,
    north: flags[3],
    lonOffset: flags[4],
    west: flags[5],
    ssid: ssid,
  );
}

num _micEMinutes(int tens, int units, int hundredths, int ambiguity) {
  switch (ambiguity) {
    case 0:
      return tens * 10 + units + hundredths / 100;
    case 1:
      return tens * 10 + units + (hundredths ~/ 10) / 10 + 0.05;
    case 2:
      return tens * 10 + units + 0.5;
    case 3:
      return tens * 10 + 5;
    default:
      return 30;
  }
}

const String TYPE_CODES = "`'>] ";

final RegExp MIC_E_LOCATOR = RegExp(r'^([A-Ra-r]{2}[0-9]{2}(?:[A-Xa-x]{2})?)/G');

/// `` ` ``, `'`, 0x1c, 0x1d: a Mic-E report.
MicEReport decodeMicE(DecodeContext ctx, String s) {
  // The Rev 0 beta data type identifiers are obsolete: said at the DTI, before anything is checked.
  if (s[0] == '\x1c' || s[0] == '\x1d') ctx.info('obsolete-format');
  final dest = _decodeMicEDestination(ctx, ctx.destination);
  if (s.length < 9) ctx.fail('invalid-mic-e-information');
  int b(int k) => s.codeUnitAt(k);
  if (b(1) < 38 || b(1) > 127 || b(2) < 38 || b(2) > 97 || b(3) < 28 || b(3) > 127) {
    ctx.fail('invalid-mic-e-information');
  }
  if (b(4) < 28 || b(4) > 127 || b(5) < 28 || b(5) > 127 || b(6) < 28 || b(6) > 127) {
    ctx.fail('invalid-mic-e-information');
  }
  // Latitude
  final d = dest.digits;
  int digit(String c) => c == ' ' ? 0 : c.codeUnitAt(0) - 48;
  final latDegrees = digit(d[0]) * 10 + digit(d[1]);
  final latMinutes = _micEMinutes(digit(d[2]), digit(d[3]), digit(d[4]) * 10 + digit(d[5]), dest.ambiguity);
  // Longitude
  var lonDegrees = b(1) - 28;
  if (dest.lonOffset) lonDegrees += 100;
  if (lonDegrees >= 180 && lonDegrees <= 189) {
    lonDegrees -= 80;
  } else if (lonDegrees >= 190 && lonDegrees <= 199) {
    lonDegrees -= 190;
  }
  var lonMin = b(2) - 28;
  if (lonMin >= 60) lonMin -= 60;
  final lonHundredths = b(3) - 28;
  if (lonDegrees > 179) ctx.fail('invalid-mic-e-information');
  final lonMinutes = _micEMinutes(lonMin ~/ 10, lonMin % 10, lonHundredths, dest.ambiguity);
  // Speed and course
  final sp = b(4) - 28;
  final dc = b(5) - 28;
  final se = b(6) - 28;
  var speed = sp * 10 + dc ~/ 10;
  if (speed >= 800) speed -= 800;
  var course = (dc % 10) * 100 + se;
  if (course >= 400) course -= 400;
  var courseOk = true;
  if (course > 360) {
    ctx.tolerate('out-of-range-value');
    courseOk = false;
  }
  final code = s[7];
  final table = s[8];
  if (!isSymbolTable(table)) ctx.fail('invalid-symbol-table');
  final codeValue = code.codeUnitAt(0);
  if (codeValue < 0x21 || codeValue > 0x7e) ctx.fail('invalid-symbol-code');
  final latitude = (dest.north ? 1 : -1) * (latDegrees + latMinutes / 60);
  final longitude = (dest.west ? -1 : 1) * (lonDegrees + lonMinutes / 60);
  final pos = RawPosition(
    latDegrees: latDegrees,
    latMinutes: latMinutes,
    latSouth: !dest.north,
    lonDegrees: lonDegrees,
    lonMinutes: lonMinutes,
    lonWest: dest.west,
    latitude: latitude,
    longitude: longitude,
    ambiguity: dest.ambiguity,
    symbol: AprsSymbol(table, code),
    compressed: false,
    csBlank: true,
    length: 9,
  );
  final f = PositionedFields(latitude: pos.latitude, longitude: pos.longitude, symbol: pos.symbol);
  if (pos.ambiguity > 0) f.ambiguity = pos.ambiguity;
  if (courseOk && course != 0) f.courseDegrees = course;
  f.speedKnots = speed;

  // Status text
  var text = s.substring(9);
  if (text.contains('\xff')) {
    ctx.tolerate('kenwood-ff-padding');
    text = text.replaceAll('\xff', '');
  }
  // Rev 0 binary telemetry, looked for once the 0xFF padding is gone (vectors interpretations.md).
  List<int>? legacyTelemetry;
  if (text.length >= 6 && text[0] == '\x1d') {
    ctx.info('obsolete-format');
    legacyTelemetry = [for (var i = 1; i < 6; i++) text.codeUnitAt(i)];
    text = text.substring(6);
  }
  String? typeCode;
  if (text.isNotEmpty && TYPE_CODES.contains(text[0])) {
    typeCode = text[0];
    text = text.substring(1);
  } else if (text.isNotEmpty) {
    ctx.info('mic-e-missing-device-type');
  }
  String? deviceSuffix;
  if (typeCode != null) {
    deviceSuffix = findMicESuffix(typeCode, text);
    if (deviceSuffix != null) text = text.substring(0, text.length - deviceSuffix.length);
  }
  num? altitudeFeet;
  var pendingLaterWarning = false;
  void flushLaterWarning() {
    if (pendingLaterWarning) ctx.allows('mic-e-altitude-not-first');
    pendingLaterWarning = false;
  }

  void missingSpace() {
    if (ctx.options.tolerates('missing-space-after-locator')) flushLaterWarning();
    ctx.tolerate('missing-space-after-locator');
  }

  ExtensionFound? extension;
  var extensionAfterLocator = false;
  var spacelessExtension = false;
  // The locator as sent: at the start of the status text after any type code or leading altitude.
  RegExpMatch? sentLocator;
  // False after a leading altitude: a PHG or RNG is then looked for in the lifted text.
  var extensionLooked = true;
  // `text` is a working copy: each element lifted from it leaves lift marks in its place, so no
  // later element is read across the place one came from.
  final altFirst = RegExp(r'^([!-{]{3})[}]').firstMatch(text);
  if (altFirst != null) {
    altitudeFeet = (base91Value(altFirst.group(1)!) - 10000) / METRES_PER_FOOT;
    text = text.substring(4);
    sentLocator = MIC_E_LOCATOR.firstMatch(text);
    extensionLooked = false;
    if (sentLocator == null) {
      // A PHG, RNG or DFS straight after the leading altitude is lifted before telemetry is looked
      // for, so a bar in it (a PHG height code may be any of `0` to `~`) never opens telemetry.
      extension = extensionAt(text, 0);
      if (extension != null) {
        text = maskRange(text, 0, extension.length);
        extensionLooked = true;
      }
    }
    if (sentLocator != null) {
      // After a leading altitude and a locator, a PHG or RNG is read where it is as sent, as it is
      // after a locator at the start; one found only once something is lifted is late.
      extensionLooked = true;
      final locLen = sentLocator.group(0)!.length;
      final at = _charAt(text, locLen) == ' ' ? locLen + 1 : locLen;
      extension = extensionAt(text, at);
      if (extension != null) {
        text = maskRange(text, at, at + extension.length);
        extensionAfterLocator = true;
        if (at == locLen) spacelessExtension = true;
      }
    }
  } else {
    // A data extension straight after the type code, or after a locator there and its space, is
    // read first, so its bytes are never taken for an altitude later in the text (`0PH}` in
    // `PHG3330PH}`).
    final loc = MIC_E_LOCATOR.firstMatch(text);
    sentLocator = loc;
    // With the space missing (`missing-space-after-locator`) it is read as if it were there.
    final locLen = loc?.group(0)!.length;
    final at = loc != null ? (_charAt(text, locLen!) == ' ' ? locLen + 1 : locLen) : 0;
    extension = extensionAt(text, at);
    if (extension != null) {
      text = maskRange(text, at, at + extension.length);
      extensionAfterLocator = at > 0;
      if (loc != null && at == locLen) spacelessExtension = true;
    }
    // A locator at the start is taken before a later altitude is looked for, and the altitude
    // search never uses its bytes (vectors rulings).
    final locEnd = loc != null && !(extension != null && !extensionAfterLocator) ? locLen! : 0;
    // It never uses a byte of a `/A=` altitude that stands whole as sent (as it never uses a
    // locator's or a PHG's): `x/A=000100}` is an altitude of 100 feet and the comment `x}`.
    final laterRe = RegExp(r'([!-{]{3})[}]');
    final wholeAltitude = RegExp(ALTITUDE_RE.pattern);
    var later = _firstMatchFrom(laterRe, text, locEnd);
    var alt = _firstMatchFrom(wholeAltitude, text, 0);
    while (later != null) {
      final laterStart = later.start;
      // Both are found in order and each altitude is passed once, so the search is one pass.
      while (alt != null && alt.end <= laterStart) {
        alt = _firstMatchFrom(wholeAltitude, text, alt.end);
      }
      if (alt == null || alt.start >= laterStart + 4) break;
      later = _firstMatchFrom(laterRe, text, laterStart + 1);
    }
    // A strict decoder declines a later altitude and leaves it as text.
    // A missing locator space is always met first (RULED R9), so the warning waits for it.
    if (later != null && ctx.options.tolerates('mic-e-altitude-not-first')) {
      pendingLaterWarning = true;
      altitudeFeet = (base91Value(later.group(1)!) - 10000) / METRES_PER_FOOT;
      text = maskRange(text, later.start, later.start + 4);
    }
  }
  if (altitudeFeet != null) f.altitudeFeet = altitudeFeet;
  // Base-91 telemetry and the !DAO! are lifted before the locator is read, so a locator followed
  // straight by either has no missing space (vectors rulings, F16).
  final pre = liftTelemetryAndDao(text);
  text = pre.rest;
  // A locator is read only at the start of the status text as sent, after any type code or a Mic-E
  // altitude there; after a PHG or RNG, say, it is text (vectors rulings, F17).
  String? locator;
  var loc = extension != null && !extensionAfterLocator ? null : sentLocator;
  // Nothing lifted (a !DAO!, telemetry) may stand before or inside the locator.
  if (loc != null) {
    final l = loc;
    if (pre.removed.any((r) => r[0] < l.start + l.group(0)!.length)) loc = null;
  }
  if (loc != null) {
    locator = loc.group(1)!.toUpperCase();
    text = text.substring(loc.group(0)!.length);
    // The space is judged on the text left, with the lifted places ignored. A PHG or RNG straight
    // after the locator means its space is missing, whatever follows it.
    final left = stripLifts(text);
    if (spacelessExtension) {
      // The extension is already out of the text, so a space now at its start is the comment's
      // own leading delimiter, dropped once with the rest (not the locator's missing space).
      missingSpace();
    } else if (left.isNotEmpty) {
      if (left[0] == ' ') {
        var k = 0;
        while (isLiftMark(_charAt(text, k))) {
          k++;
        }
        text = _slice(text, 0, k) + _slice(text, k + 1);
      } else {
        missingSpace();
      }
    }
  }
  flushLaterWarning();
  // After a locator, a PHG or RNG not there as sent (found only once something is lifted) is late.
  final afterLocatorLate = loc != null && extension == null && extensionLooked;
  final lifted = liftMicEComment(ctx, text, pos.symbol, extension, pre, !afterLocatorLate).lifted;
  // The !DAO! is structure, so it is judged before the text's encoding.
  applyDao(ctx, f, pos, lifted.dao);
  applyLiftedTo(ctx, f, lifted);
  // An altitude lifted from the text is a `/A=` in feet; one in the Mic-E bytes is in metres.
  final altitudeInComment = lifted.altitudeFeet != null;

  final dti = s[0];
  final out = MicEReport(
    micEMessage: dest.message,
    oldData: dti == "'" || dti == '\x1d',
    altitudeInComment: altitudeInComment,
    typeCode: typeCode,
    deviceSuffix: deviceSuffix,
    locator: locator,
    legacyTelemetry: legacyTelemetry,
    destinationSsid: dest.ssid != 0 ? dest.ssid : null,
  );
  out.copyPositionedFrom(f);
  return out;
}

Match? _firstMatchFrom(RegExp re, String s, int from) {
  for (final m in re.allMatches(s, from)) {
    return m;
  }
  return null;
}
