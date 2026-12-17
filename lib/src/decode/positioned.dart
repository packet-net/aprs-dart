// Positions, and everything that can follow one: data extensions, weather data, and the
// structured elements lifted out of a comment (APRS12c ch. 6-9, 12, 13, 18).

import 'dart:math' as math;

import '../types.dart';
import 'context.dart';

// ---- small helpers

String? _charAt(String s, int i) => i >= 0 && i < s.length ? s[i] : null;

String _slice(String s, int start, [int? end]) {
  final a = start < 0 ? 0 : (start > s.length ? s.length : start);
  final b = end == null ? s.length : (end < a ? a : (end > s.length ? s.length : end));
  return s.substring(a, b);
}

bool isDigit(String? c) {
  if (c == null || c.isEmpty) return false;
  return c.compareTo('0') >= 0 && c.compareTo('9') <= 0;
}

bool isBase91(String? c) {
  if (c == null || c.isEmpty) return false;
  final code = c.codeUnitAt(0);
  return code >= 33 && code <= 123;
}

int base91Value(String s) {
  var v = 0;
  for (var i = 0; i < s.length; i++) {
    v = v * 91 + (s.codeUnitAt(i) - 33);
  }
  return v;
}

bool isPrintableSymbolCode(String? c) {
  if (c == null || c.isEmpty) return false;
  final code = c.codeUnitAt(0);
  return code >= 0x21 && code <= 0x7e;
}

/// Whether `c` can be an uncompressed symbol table identifier: `/`, `\`, `0`-`9`, `A`-`Z`.
bool isSymbolTable(String? c) {
  if (c == null || c.isEmpty) return false;
  if (c == '/' || c == '\\') return true;
  if (isDigit(c)) return true;
  final code = c.codeUnitAt(0);
  return code >= 0x41 && code <= 0x5a;
}

bool isCompressedTable(String? c) {
  if (c == null || c.isEmpty) return false;
  if (c == '/' || c == '\\') return true;
  final code = c.codeUnitAt(0);
  return (code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x6a);
}

/// Knots to mph, exactly: a nautical mile is 1852 m and a statute mile 1609.344 m.
const double KNOTS_TO_MPH = 1852 / 1609.344;
const double METRES_PER_FOOT = 0.3048;

// ---- timestamps

/// A 7-byte timestamp shaped `ddhhmmz`, `ddhhmm/` or `hhmmssh` at `i`, without checking ranges.
AprsTimestamp? timestampAt(String s, int i) {
  if (s.length < i + 7) return null;
  for (var k = 0; k < 6; k++) {
    if (!isDigit(s[i + k])) return null;
  }
  final a = int.parse(s.substring(i, i + 2));
  final b = int.parse(s.substring(i + 2, i + 4));
  final c = int.parse(s.substring(i + 4, i + 6));
  switch (s[i + 6]) {
    case 'z':
      return AprsTimestamp('dhm-zulu', day: a, hour: b, minute: c);
    case '/':
      return AprsTimestamp('dhm-local', day: a, hour: b, minute: c);
    case 'h':
      return AprsTimestamp('hms', hour: a, minute: b, second: c);
    default:
      return null;
  }
}

/// Whether a timestamp's fields are in range.
bool timestampValid(AprsTimestamp t) {
  switch (t.kind) {
    case 'dhm-zulu':
    case 'dhm-local':
      return t.day >= 1 && t.day <= 31 && t.hour <= 23 && t.minute <= 59;
    case 'hms':
      return t.hour <= 23 && t.minute <= 59 && t.second <= 59;
    case 'mdhm':
      return t.month >= 1 && t.month <= 12 && t.day >= 1 && t.day <= 31 && t.hour <= 23 && t.minute <= 59;
  }
  return false;
}

// ---- positions

/// A decoded position, before any `!DAO!` is applied.
class RawPosition {
  int latDegrees;
  num latMinutes;
  bool latSouth;
  int lonDegrees;
  num lonMinutes;
  bool lonWest;

  /// For a compressed position, the decoded degrees.
  num latitude;
  num longitude;
  int ambiguity;
  AprsSymbol symbol;
  bool compressed;

  /// Compressed: the cs bytes were blank (a space).
  bool csBlank;
  CompressionType? compression;

  /// Compressed cs: course/speed.
  num? csCourse;
  num? csCourseRaw;
  num? csSpeedKnots;
  num? csRangeMiles;
  num? csAltitudeFeet;

  /// Bytes consumed.
  int length;

  RawPosition({
    required this.latDegrees,
    required this.latMinutes,
    required this.latSouth,
    required this.lonDegrees,
    required this.lonMinutes,
    required this.lonWest,
    required this.latitude,
    required this.longitude,
    required this.ambiguity,
    required this.symbol,
    required this.compressed,
    required this.csBlank,
    this.compression,
    this.csCourse,
    this.csCourseRaw,
    this.csSpeedKnots,
    this.csRangeMiles,
    this.csAltitudeFeet,
    required this.length,
  });
}

int? ambiguityDigits(List<String> chars) {
  // chars are the four blankable digits, most significant first; blanks must trail.
  var blanks = 0;
  for (var k = chars.length - 1; k >= 0; k--) {
    if (chars[k] == ' ') {
      blanks++;
    } else {
      break;
    }
  }
  for (var k = 0; k < chars.length - blanks; k++) {
    if (!isDigit(chars[k])) return null;
  }
  return blanks;
}

num ambiguousMinutes(String tens, String units, String tenths, String hundredths, int ambiguity) {
  int d(String c) => isDigit(c) ? c.codeUnitAt(0) - 48 : 0;
  switch (ambiguity) {
    case 0:
      return d(tens) * 10 + d(units) + d(tenths) / 10 + d(hundredths) / 100;
    case 1:
      return d(tens) * 10 + d(units) + d(tenths) / 10 + 0.05;
    case 2:
      return d(tens) * 10 + d(units) + 0.5;
    case 3:
      return d(tens) * 10 + 5;
    default:
      return 30;
  }
}

/// Parses an uncompressed position (`ddmm.hhN/dddmm.hhW$`) at `i`; 19 bytes.
RawPosition parseUncompressed(DecodeContext ctx, String s, int i) {
  if (s.length < i + 19) ctx.fail('truncated');
  // Latitude
  final lat = s.substring(i, i + 8);
  if (!isDigit(lat[0]) || !isDigit(lat[1]) || lat[4] != '.') ctx.fail('invalid-latitude');
  final latAmbiguity = ambiguityDigits([lat[2], lat[3], lat[5], lat[6]]);
  if (latAmbiguity == null) ctx.fail('invalid-latitude');
  final latDegrees = int.parse(lat.substring(0, 2));
  final latMinutes = ambiguousMinutes(lat[2], lat[3], lat[5], lat[6], latAmbiguity);
  final rawLatMinutes = ambiguousMinutes(lat[2], lat[3], lat[5], lat[6], 0);
  // The latitude it reports is the centre of its ambiguity box, so 90 degrees with blanked
  // minutes (centred on 90 degrees 30 minutes) is past the pole.
  if (rawLatMinutes >= 60 || latDegrees > 90 || (latDegrees == 90 && (rawLatMinutes > 0 || latMinutes > 0))) {
    ctx.fail('invalid-latitude');
  }
  var ns = lat[7];
  if (ns == 'n' || ns == 's') {
    ctx.tolerate('lowercase-hemisphere');
    ns = ns.toUpperCase();
  }
  if (ns != 'N' && ns != 'S') ctx.fail('invalid-latitude');
  // Symbol table
  final table = s[i + 8];
  if (!isSymbolTable(table)) ctx.fail('invalid-symbol-table');
  // Longitude
  final lon = s.substring(i + 9, i + 18);
  if (!isDigit(lon[0]) || !isDigit(lon[1]) || !isDigit(lon[2]) || lon[5] != '.') ctx.fail('invalid-longitude');
  // The latitude alone sets the ambiguity: a longitude place it blanks may hold a digit or a
  // space, and is ignored; every other place is a digit (vectors interpretations.md, "Longitude
  // blanks follow the latitude").
  final lonPlaces = [lon[3], lon[4], lon[6], lon[7]];
  for (var k = 0; k < 4; k++) {
    final ignored = k >= 4 - latAmbiguity;
    if (!isDigit(lonPlaces[k]) && !(ignored && lonPlaces[k] == ' ')) ctx.fail('invalid-longitude');
  }
  final lonDegrees = int.parse(lon.substring(0, 3));
  final lonMinutes = ambiguousMinutes(lon[3], lon[4], lon[6], lon[7], latAmbiguity);
  // The places the ambiguity blanks are ignored, so only the others are range-checked.
  final kept = [for (var k = 0; k < 4; k++) k >= 4 - latAmbiguity ? '0' : lonPlaces[k]];
  final rawLonMinutes = ambiguousMinutes(kept[0], kept[1], kept[2], kept[3], 0);
  // As for the latitude, the centre of an ambiguous 180 degrees is past 180.
  if (rawLonMinutes >= 60 || lonDegrees > 180 || (lonDegrees == 180 && (rawLonMinutes > 0 || lonMinutes > 0))) {
    ctx.fail('invalid-longitude');
  }
  var ew = lon[8];
  if (ew == 'e' || ew == 'w') {
    ctx.tolerate('lowercase-hemisphere');
    ew = ew.toUpperCase();
  }
  if (ew != 'E' && ew != 'W') ctx.fail('invalid-longitude');
  final code = s[i + 18];
  if (!isPrintableSymbolCode(code)) ctx.fail('invalid-symbol-code');
  final latitude = (ns == 'S' ? -1 : 1) * (latDegrees + latMinutes / 60);
  final longitude = (ew == 'W' ? -1 : 1) * (lonDegrees + lonMinutes / 60);
  return RawPosition(
    latDegrees: latDegrees,
    latMinutes: latMinutes,
    latSouth: ns == 'S',
    lonDegrees: lonDegrees,
    lonMinutes: lonMinutes,
    lonWest: ew == 'W',
    // A zero coordinate keeps its hemisphere as the sign of zero, so it is written back the same.
    latitude: latitude,
    longitude: longitude,
    ambiguity: latAmbiguity,
    symbol: AprsSymbol(table, code),
    compressed: false,
    csBlank: true,
    length: 19,
  );
}

const List<String> COMPRESSION_SOURCES = ['other', 'gll', 'gga', 'rmc'];
const List<String> COMPRESSION_ORIGINS = [
  'compressed',
  'tnc-beacon-text',
  'software',
  'reserved3',
  'kpc3',
  'pico',
  'other-tracker',
  'digipeater-conversion',
];

/// Decodes a compression type byte's value (0-63).
CompressionType compressionTypeOf(int t) {
  return CompressionType(
    fix: (t & 0x20) != 0 ? 'current' : 'old',
    source: COMPRESSION_SOURCES[(t >> 3) & 3],
    origin: COMPRESSION_ORIGINS[t & 7],
  );
}

/// Parses a compressed position (`/YYYYXXXX$csT`) at `i`; 13 bytes.
RawPosition parseCompressed(DecodeContext ctx, String s, int i) {
  if (s.length < i + 13) ctx.fail('truncated');
  var table = s[i];
  if (table.compareTo('a') >= 0 && table.compareTo('j') <= 0) {
    table = String.fromCharCode(table.codeUnitAt(0) - 49); // a-j -> 0-9
  }
  for (var k = 1; k <= 8; k++) {
    if (!isBase91(s[i + k])) ctx.fail('invalid-compressed-position');
  }
  final latitude = 90 - base91Value(s.substring(i + 1, i + 5)) / 380926;
  final longitude = -180 + base91Value(s.substring(i + 5, i + 9)) / 190463;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    ctx.fail('invalid-compressed-position');
  }
  final code = s[i + 9];
  if (!isPrintableSymbolCode(code)) ctx.fail('invalid-symbol-code');
  final c = s[i + 10];
  final sByte = s[i + 11];
  final tByte = s[i + 12];
  final pos = RawPosition(
    latDegrees: 0,
    latMinutes: 0,
    latSouth: false,
    lonDegrees: 0,
    lonMinutes: 0,
    lonWest: false,
    latitude: latitude,
    longitude: longitude,
    ambiguity: 0,
    symbol: AprsSymbol(table, code),
    compressed: true,
    csBlank: c == ' ',
    length: 13,
  );
  if (c == ' ') return pos;
  if (!isBase91(c) || !isBase91(sByte) || !isBase91(tByte)) ctx.fail('invalid-compressed-position');
  var t = tByte.codeUnitAt(0) - 33;
  if ((t & 0xc0) != 0) {
    ctx.tolerate('compression-type-reserved-bits');
    t &= 0x3f;
  }
  pos.compression = compressionTypeOf(t);
  final cv = c.codeUnitAt(0) - 33;
  final sv = sByte.codeUnitAt(0) - 33;
  if (pos.compression!.source == 'gga') {
    pos.csAltitudeFeet = math.pow(1.002, cv * 91 + sv);
  } else if (cv <= 89) {
    pos.csCourseRaw = cv * 4;
    pos.csCourse = cv == 0 ? 360 : cv * 4;
    pos.csSpeedKnots = math.pow(1.08, sv) - 1;
  } else {
    pos.csRangeMiles = 2 * math.pow(1.08, sv);
  }
  return pos;
}

/// Parses a position at `i`, uncompressed or compressed by its first byte.
RawPosition parsePosition(DecodeContext ctx, String s, int i) {
  final c = _charAt(s, i);
  if (c == null) ctx.fail('truncated');
  if (isDigit(c)) return parseUncompressed(ctx, s, i);
  if (isCompressedTable(c)) return parseCompressed(ctx, s, i);
  return ctx.fail('invalid-position');
}

/// Whether a position decodes at `i`, without reporting anything.
bool positionDecodesAt(DecodeContext ctx, String s, int i) {
  final probe = DecodeContext(ctx.options, ctx.destination);
  // A throwaway context: diagnostics go nowhere and every defect is tolerated silently.
  try {
    parsePosition(probe, s, i);
    return true;
  } catch (_) {
    return false;
  }
}

// ---- !DAO!

class DaoFound {
  final int start;
  final Dao dao;
  final num latAdd;
  final num lonAdd;

  DaoFound({required this.start, required this.dao, required this.latAdd, required this.lonAdd});
}

DaoFound? daoAt(String s, int p) {
  if (_charAt(s, p) != '!' || _charAt(s, p + 4) != '!') return null;
  final d = s[p + 1];
  final a = s[p + 2];
  final o = s[p + 3];
  if (d.compareTo('A') >= 0 && d.compareTo('Z') <= 0) {
    if (a == ' ' && o == ' ') {
      return DaoFound(
        start: p,
        dao: Dao(datum: d, precision: 'none'),
        latAdd: 0,
        lonAdd: 0,
      );
    }
    if (isDigit(a) && isDigit(o)) {
      return DaoFound(
        start: p,
        dao: Dao(datum: d, precision: 'thousandths'),
        latAdd: (a.codeUnitAt(0) - 48) / 1000,
        lonAdd: (o.codeUnitAt(0) - 48) / 1000,
      );
    }
    return null;
  }
  if (isDigit(d)) {
    // A local datum (0-9) has no case to say how to read A and O, so it only carries spaces
    // (vectors interpretations.md, "!DAO! datum digits").
    if (a == ' ' && o == ' ') {
      return DaoFound(
        start: p,
        dao: Dao(datum: d, precision: 'none'),
        latAdd: 0,
        lonAdd: 0,
      );
    }
    return null;
  }
  if (d.compareTo('a') >= 0 && d.compareTo('z') <= 0) {
    final datum = d.toUpperCase();
    if (a == ' ' && o == ' ') {
      return DaoFound(
        start: p,
        dao: Dao(datum: datum, precision: 'none'),
        latAdd: 0,
        lonAdd: 0,
      );
    }
    if (isBase91(a) && isBase91(o)) {
      return DaoFound(
        start: p,
        dao: Dao(datum: datum, precision: 'base91'),
        latAdd: (a.codeUnitAt(0) - 33) / 91 / 100,
        lonAdd: (o.codeUnitAt(0) - 33) / 91 / 100,
      );
    }
    return null;
  }
  return null;
}

// ---- base-91 comment telemetry

class TelemetryFound {
  final int start;
  final int end; // exclusive
  final CommentTelemetry telemetry;

  TelemetryFound(this.start, this.end, this.telemetry);
}

/// The telemetry is the LAST pair of neighbouring bars that encloses a valid block: 4 to 14 bytes, an
/// even number, each 0x21 to 0x7B (vectors R27). Bars around anything else are text. One scan over
/// the bars and at most 15 bytes looked at per pair, so linear in the text.
TelemetryFound? findCommentTelemetry(String s) {
  var last = s.lastIndexOf('|');
  while (last > 0) {
    final prev = s.lastIndexOf('|', last - 1);
    if (prev < 0) return null;
    final length = last - prev - 1;
    if (length >= 4 && length <= 14 && length % 2 == 0) {
      var valid = true;
      for (var k = prev + 1; k < last; k++) {
        if (!isBase91(s[k])) {
          valid = false;
          break;
        }
      }
      if (valid) {
        final body = s.substring(prev + 1, last);
        final values = <int>[];
        for (var k = 0; k < body.length; k += 2) {
          values.add(base91Value(body.substring(k, k + 2)));
        }
        final sequence = values[0];
        final rest = values.sublist(1);
        // The binary value is eight channels; bits 9-13 are reserved and ignored (APRS12c ch. 13).
        final telemetry = rest.length == 6
            ? CommentTelemetry(sequence: sequence, analog: rest.sublist(0, 5), digital: rest[5] & 0xff)
            : CommentTelemetry(sequence: sequence, analog: rest);
        return TelemetryFound(prev, last + 1, telemetry);
      }
    }
    last = prev;
  }
  return null;
}

// ---- data extensions

const List<String> AREA_SHAPES = [
  'open-circle',
  'line-down-right',
  'open-ellipse',
  'open-triangle',
  'open-box',
  'filled-circle',
  'line-down-left',
  'filled-ellipse',
  'filled-triangle',
  'filled-box',
];
const List<String> AREA_COLORS = [
  'black',
  'blue',
  'green',
  'cyan',
  'red',
  'violet',
  'yellow',
  'gray',
  'black-low',
  'blue-low',
  'green-low',
  'cyan-low',
  'red-low',
  'violet-low',
  'yellow-low',
  'gray-low',
];

final RegExp PHG_RE = RegExp(r'^PHG([0-9])([0-~])([0-9])([0-9])(?:([1-9A-Z])/)?');
final RegExp RNG_RE = RegExp(r'^RNG([0-9]{4})');
final RegExp DFS_RE = RegExp(r'^DFS([0-9])([0-~])([0-9])([0-9])');
final RegExp CSE_SPD_RE = RegExp(r'^([0-9]{3}|\.{3}| {3})/([0-9]{3}|\.{3}| {3})');

int rateValue(String c) {
  return isDigit(c) ? c.codeUnitAt(0) - 48 : c.codeUnitAt(0) - 55;
}

class ExtensionFound {
  final int length;
  final Phg? phg;
  final num? rangeMiles;
  final Dfs? dfs;

  ExtensionFound({required this.length, this.phg, this.rangeMiles, this.dfs});
}

ExtensionFound? extensionAt(String s, int i) {
  final t = _slice(s, i, i + 9);
  var m = PHG_RE.firstMatch(t);
  if (m != null) {
    final phg = Phg(
      power: num.parse(m.group(1)!),
      height: m.group(2)!.codeUnitAt(0) - 48,
      gain: num.parse(m.group(3)!),
      directivity: num.parse(m.group(4)!),
      beaconsPerHour: m.group(5) != null ? rateValue(m.group(5)!) : null,
    );
    return ExtensionFound(length: m.group(0)!.length, phg: phg);
  }
  m = RNG_RE.firstMatch(t);
  if (m != null) return ExtensionFound(length: 7, rangeMiles: num.parse(m.group(1)!));
  m = DFS_RE.firstMatch(t);
  if (m != null) {
    return ExtensionFound(
      length: 7,
      dfs: Dfs(
        strength: num.parse(m.group(1)!),
        height: m.group(2)!.codeUnitAt(0) - 48,
        gain: num.parse(m.group(3)!),
        directivity: num.parse(m.group(4)!),
      ),
    );
  }
  return null;
}

class LaterExtension {
  final int start;
  final ExtensionFound ext;
  LaterExtension(this.start, this.ext);
}

LaterExtension? findLaterExtension(String s) {
  for (final key in ['PHG', 'RNG', 'DFS']) {
    var from = 0;
    for (;;) {
      final p = s.indexOf(key, from);
      if (p < 0) break;
      final ext = extensionAt(s, p);
      if (ext != null) return LaterExtension(p, ext);
      from = p + 1;
    }
  }
  return null;
}

int? threeDigits(String? v) {
  return v != null && RegExp(r'^[0-9]{3}$').hasMatch(v) ? int.parse(v) : null;
}

// ---- voice frequency (APRS12c ch. 18)

const Map<String, int> MICROWAVE_BASE = {
  'A': 1200,
  'B': 2300,
  'C': 2400,
  'D': 3400,
  'E': 5600,
  'F': 5700,
  'G': 5800,
  'H': 10100,
  'I': 10200,
  'J': 10300,
  'K': 10400,
  'L': 10500,
  'M': 24000,
  'N': 24100,
  'O': 24200,
};

// The band letter is upper case (A96.000MHz is 1296 MHz); only MHz may be in any case.
final RegExp FREQ_KHZ_RE = RegExp(r'^([0-9]{3}|[A-O][0-9]{2})\.([0-9]{3})[Mm][Hh][Zz]');
final RegExp FREQ_10KHZ_RE = RegExp(r'^([0-9]{3}|[A-O][0-9]{2})\.([0-9]{2}) [Mm][Hh][Zz]');

num frequencyMhz(String whole, String fraction) {
  final first = whole[0];
  final base = isDigit(first) ? num.parse(whole) : MICROWAVE_BASE[first]! + num.parse(whole.substring(1));
  return base + num.parse(fraction) / math.pow(10, fraction.length);
}

class FrequencyFound {
  final VoiceFrequency frequency;

  /// Where the frequency and its fields end in the working text.
  final int end;

  FrequencyFound(this.frequency, this.end);
}

// ---- lift marks

/// Elements are lifted from a working copy of the text by overwriting their bytes with a mark, so
/// indices stay those of the text as sent and no recogniser, whose character classes never take a
/// mark, reads across a lifted element. The comment is the text left with the marks removed.
const String LIFT = '\u0100';

/// The mark for a lifted `/A=` altitude, the one element a frequency's fields read past.
const String LIFT_ALTITUDE = '\u0101';

bool isLiftMark(String? c) {
  return c == LIFT || c == LIFT_ALTITUDE;
}

String maskRange(String s, int a, int b, [String mark = LIFT]) {
  return s.substring(0, a) + mark * (b - a) + s.substring(b);
}

/// The text left: `s` without its lift marks.
String stripLifts(String s) {
  return s.replaceAll(RegExp('[\u0100\u0101]'), '');
}

/// Parses a voice frequency and its tone, offset and range fields from `from` in `s`, a working text
/// where each lifted element is a run of lift marks. The frequency and each field stand whole in
/// the text; a field is complete when a space, the end or any mark follows it, and only a lifted
/// `/A=` may stand between the frequency or a field and the next field's leading space.
FrequencyFound? frequencyAt(String s, int from) {
  final t = _slice(s, from);
  var m = FREQ_KHZ_RE.firstMatch(t);
  var tenKhz = false;
  if (m == null) {
    m = FREQ_10KHZ_RE.firstMatch(t);
    tenKhz = true;
  }
  if (m == null) return null;
  final freq = VoiceFrequency(mhz: frequencyMhz(m.group(1)!, m.group(2)!));
  if (tenKhz) freq.tenKhzResolution = true;
  var p = from + m.group(0)!.length;
  Match? fieldAt(RegExp re) {
    var q = p;
    while (_charAt(s, q) == LIFT_ALTITUDE) {
      q++;
    }
    if (_charAt(s, q) != ' ') return null;
    final r = re.firstMatch(_slice(s, q + 1));
    if (r == null) return null;
    final after = _charAt(s, q + 1 + r.group(0)!.length);
    if (after != null && after != ' ' && !isLiftMark(after)) return null;
    p = q;
    return r;
  }

  var r = fieldAt(RegExp(r'^(?:([TtCcDd])([0-9]{3})|([Tt])off|(1|l)750)'));
  if (r != null) {
    if (r.group(1) != null) {
      final kind = r.group(1)!.toLowerCase() == 't'
          ? 'tone'
          : r.group(1)!.toLowerCase() == 'c'
          ? 'ctcss'
          : 'dcs';
      freq.tone = kind;
      freq.toneValue = num.parse(r.group(2)!);
      if (r.group(1)!.compareTo('a') >= 0) freq.narrow = true;
    } else if (r.group(3) != null) {
      freq.tone = 'off';
      if (r.group(3) == 't') freq.narrow = true;
    } else {
      freq.tone = 'tone-burst';
      if (r.group(4) == 'l') freq.narrow = true;
    }
    p += 1 + r.group(0)!.length;
  }
  r = fieldAt(RegExp(r'^([+-])([0-9]{3})'));
  if (r != null) {
    freq.offsetKhz = (r.group(1) == '-' ? -1 : 1) * num.parse(r.group(2)!) * 10;
    p += 1 + r.group(0)!.length;
  }
  r = fieldAt(RegExp(r'^R([0-9]{2})([mk])'));
  if (r != null) {
    freq.range = num.parse(r.group(1)!);
    if (r.group(2) == 'k') freq.rangeKm = true;
    p += 1 + r.group(0)!.length;
  }
  return FrequencyFound(sortFrequency(freq), p);
}

VoiceFrequency sortFrequency(VoiceFrequency f) {
  final out = VoiceFrequency(mhz: f.mhz);
  if (f.tone != null) out.tone = f.tone;
  if (f.toneValue != null) out.toneValue = f.toneValue;
  if (f.offsetKhz != null) out.offsetKhz = f.offsetKhz;
  if (f.range != null) out.range = f.range;
  if (f.rangeKm) out.rangeKm = true;
  if (f.narrow) out.narrow = true;
  if (f.tenKhzResolution) out.tenKhzResolution = true;
  return out;
}

// ---- the positioned fields shared by positions, objects, items and Mic-E

typedef Fields = PositionedFields;

/// Options for lifting elements out of a comment.
class LiftOptions {
  /// A data extension came straight after the symbol, so none is looked for later.
  final bool extensionFound;

  /// Look for a data extension at the very start of the text first (Mic-E status text).
  final bool extensionAtStart;

  /// A data extension already read from the start of the text (Mic-E status text).
  final ExtensionFound? extension;
  final AprsSymbol symbol;

  /// An area object's line shape, whose corridor width may be in braces.
  final bool areaLine;

  /// Telemetry and the `!DAO!`, already lifted out of the text (Mic-E status text).
  final PreLifted? pre;

  LiftOptions({
    required this.extensionFound,
    this.extensionAtStart = false,
    this.extension,
    required this.symbol,
    this.areaLine = false,
    this.pre,
  });
}

/// Base-91 telemetry and a `!DAO!` lifted out of text; `rest` is the text with their places marked.
class PreLifted {
  CommentTelemetry? telemetry;
  DaoFound? dao;
  String rest;
  List<List<int>> removed;

  PreLifted({this.telemetry, this.dao, required this.rest, List<List<int>>? removed}) : removed = removed ?? [];
}

/// What the comment lifting found.
class Lifted {
  CommentTelemetry? telemetry;
  DaoFound? dao;
  num? altitudeFeet;
  String? signpost;
  num? corridorWidthMiles;
  Phg? phg;
  num? rangeMiles;
  Dfs? dfs;
  VoiceFrequency? frequency;

  /// The comment text left (binary).
  String rest;

  Lifted({required this.rest});
}

/// Lifts base-91 telemetry and the last `!DAO!` outside it, each only where its bytes stand whole in
/// `s`; their places are marked in `rest`, so nothing is read across them. `removed` holds the
/// ranges taken out.
PreLifted liftTelemetryAndDao(String s) {
  final tel = findCommentTelemetry(s);
  DaoFound? dao;
  for (var p = s.length - 5; p >= 0; p--) {
    if (tel != null && p + 5 > tel.start && p < tel.end) continue;
    final found = daoAt(s, p);
    if (found != null) {
      dao = found;
      break;
    }
  }
  final ranges = <List<int>>[];
  if (tel != null) ranges.add([tel.start, tel.end]);
  if (dao != null) ranges.add([dao.start, dao.start + 5]);
  var rest = s;
  for (final range in ranges) {
    rest = maskRange(rest, range[0], range[1]);
  }
  return PreLifted(telemetry: tel?.telemetry, dao: dao, rest: rest, removed: ranges);
}

final RegExp ALTITUDE_RE = RegExp(r'/A=(-[0-9]{5}|[0-9]{6})');

/// Lifts the structured elements out of a comment, in the order the vectors' README gives.
Lifted liftComment(DecodeContext ctx, String text, LiftOptions options) {
  final first = options.pre != null
      ? PreLifted(telemetry: options.pre!.telemetry, dao: options.pre!.dao, rest: text)
      : liftTelemetryAndDao(text);
  final lifted = Lifted(rest: first.rest);
  if (first.telemetry != null) lifted.telemetry = first.telemetry;
  if (first.dao != null) lifted.dao = first.dao;
  var s = first.rest;
  var extensionFound = options.extensionFound;
  if (options.extension != null) {
    applyExtension(lifted, options.extension!);
    extensionFound = true;
  } else if (options.extensionAtStart) {
    final ext = extensionAt(s, 0);
    if (ext != null) {
      applyExtension(lifted, ext);
      s = maskRange(s, 0, ext.length);
      extensionFound = true;
    }
  }
  // Altitude anywhere.
  final alt = ALTITUDE_RE.firstMatch(s);
  if (alt != null) {
    lifted.altitudeFeet = num.parse(alt.group(1)!);
    s = maskRange(s, alt.start, alt.end, LIFT_ALTITUDE);
  }
  // Signpost or corridor braces.
  if (isSignpost(options.symbol) || options.areaLine) {
    // The first well-formed braces wherever they are: 1-3 printable ASCII characters other than
    // a brace for a signpost, 1-3 digits for a corridor. Braces that do not qualify are comment
    // text and do not stop the search (vectors interpretations.md).
    final signpost = isSignpost(options.symbol);
    final brace = (signpost ? RegExp(r'\{([\x20-\x7a\x7c\x7e]{1,3})\}') : RegExp(r'\{([0-9]{1,3})\}')).firstMatch(s);
    if (brace != null) {
      if (signpost) {
        lifted.signpost = brace.group(1);
      } else {
        lifted.corridorWidthMiles = num.parse(brace.group(1)!);
      }
      s = maskRange(s, brace.start, brace.end);
    }
  }
  // A data extension later in the text, only when none came straight after the symbol.
  if (!extensionFound) {
    final later = findLaterExtension(s);
    if (later != null && ctx.allows('data-extension-in-comment')) {
      applyExtension(lifted, later.ext);
      s = maskRange(s, later.start, later.start + later.ext.length);
    }
  }
  // A voice frequency at the start of the text left, after at most one space or /.
  int nextBytes(int k) {
    while (isLiftMark(_charAt(s, k))) {
      k++;
    }
    return k;
  }

  final start = nextBytes(0);
  var freq = frequencyAt(s, start);
  if (freq == null && (_charAt(s, start) == ' ' || _charAt(s, start) == '/')) {
    freq = frequencyAt(s, nextBytes(start + 1));
  }
  String rest;
  if (freq != null) {
    lifted.frequency = freq.frequency;
    rest = stripLifts(_slice(s, freq.end));
    // One space after the frequency and its fields is a separator.
    if (_charAt(rest, 0) == ' ') rest = rest.substring(1);
  } else {
    rest = stripLifts(s);
  }
  // One leading delimiter.
  if (_charAt(rest, 0) == ' ' || _charAt(rest, 0) == '/') rest = rest.substring(1);
  lifted.rest = rest;
  return lifted;
}

void applyExtension(Lifted lifted, ExtensionFound ext) {
  if (ext.phg != null) lifted.phg = ext.phg;
  if (ext.rangeMiles != null) lifted.rangeMiles = ext.rangeMiles;
  if (ext.dfs != null) lifted.dfs = ext.dfs;
}

bool isSignpost(AprsSymbol symbol) {
  return symbol.table == '\\' && symbol.code == 'm';
}

// ---- weather data (APRS12c ch. 12)

const Map<String, int> WEATHER_WIDTH = {
  'c': 3,
  's': 3,
  'g': 3,
  't': 3,
  'r': 3,
  'p': 3,
  'P': 3,
  'h': 2,
  'b': 5,
  'L': 3,
  'l': 3,
  '#': 3,
};

/// The wind a weather report starts with, from an extension or the compressed cs bytes.
class WindStart {
  /// Some wind source was present (even if unknown).
  bool present;
  num? direction;
  num? speedMph;

  WindStart({this.present = false, this.direction, this.speedMph});
}

class WeatherParse {
  Weather weather;

  /// The index after the fields.
  int end;

  /// Wind came from c/s fields.
  bool windFromFields;

  WeatherParse({required this.weather, required this.end, required this.windFromFields});
}

class _WeatherFieldOptions {
  final WindStart wind;

  /// Positionless (`_`) report: c and s are its wind fields.
  final bool positionless;

  /// After a compressed position, whose cs bytes are where the wind goes.
  final bool compressed;

  /// Where trailing elements a positioned report lifts first (base-91 telemetry, a `!DAO!`) start:
  /// the weather text ends there, as it does at the end of the information field.
  final List<int>? endsAt;

  _WeatherFieldOptions({required this.wind, required this.positionless, this.compressed = false, this.endsAt});
}

/// A weather field's value: a run of dots (unknown) at most `width` long, exactly `width` spaces
/// (unknown), or digits.
String weatherValueRun(String s, int j, int width, bool signed) {
  if (_charAt(s, j) == ' ') {
    final chunk = _slice(s, j, j + width);
    return chunk == ' ' * width ? chunk : '';
  }
  if (_charAt(s, j) == '.') {
    var k = j;
    while (_charAt(s, k) == '.' && k - j < width) {
      k++;
    }
    return _slice(s, j, k);
  }
  var k = j;
  if (signed && _charAt(s, k) == '-') k++;
  final digitsFrom = k;
  while (isDigit(_charAt(s, k))) {
    k++;
  }
  if (k == digitsFrom) return '';
  return _slice(s, j, k);
}

bool isLetter(String? c) {
  if (c == null || c.isEmpty) return false;
  final v = c.codeUnitAt(0);
  return (v >= 0x61 && v <= 0x7a) || (v >= 0x41 && v <= 0x5a);
}

/// Whether a weather field this library defines, not already read (`seen`), with a value, starts at
/// `k`: the field the main loop would read there.
bool definedFieldAt(String s, int k, Set<String> seen, bool windKnown, bool positionless) {
  final letter = _charAt(s, k);
  if (letter == null) return false;
  final width = WEATHER_WIDTH[letter];
  if (width == null) return false;
  var key = letter;
  if (letter == 's') {
    key = !seen.contains('s:wind') && (seen.contains('c') || (positionless && !windKnown)) ? 's:wind' : 's:snow';
  }
  if (letter == 'l') key = 'L';
  if (seen.contains(key)) return false;
  if (letter == 'c' && windKnown) return false;
  if (key == 's:snow') {
    final v = _slice(s, k + 1, k + 4);
    if (RegExp(r'^[0-9.]{3}$').hasMatch(v) && RegExp(r'[0-9]').hasMatch(v) && !RegExp(r'\..*\.').hasMatch(v)) {
      return true;
    }
    if (v == '   ') return true;
    final dots = RegExp(r'^\.{1,3}').firstMatch(v)?.group(0);
    return dots != null && !(dots.length < 3 && isDigit(_charAt(v, dots.length)));
  }
  return weatherValueRun(s, k + 1, width, letter == 't').isNotEmpty;
}

/// Parses the run of weather fields from `j`, and reports what it finds in reading order: for a
/// position, object or item report the wind first, where the `DDD/SSS` extension belongs (missing,
/// incomplete, or sent as `c` and `s` fields), then each field's defects, then a missing gust or
/// temperature. The fields are read the same whatever is tolerated, so they are read first and
/// reported after.
WeatherParse _parseWeatherFields(DecodeContext ctx, String s, int j, _WeatherFieldOptions options) {
  final w = Weather();
  if (options.wind.direction != null) w.windDirectionDegrees = options.wind.direction;
  if (options.wind.speedMph != null) w.windSpeedMph = options.wind.speedMph;
  final seen = <String>{};
  final windKnown = options.wind.present;
  final defects = <String>[];
  final extra = <ExtraWeatherField>[];
  for (;;) {
    final letter = _charAt(s, j);
    if (letter == null) break;
    var key = letter;
    final width = WEATHER_WIDTH[letter];
    if (letter == 's') {
      // s is the wind speed once the wind comes as fields (after c, or anywhere in a positionless
      // report) until the speed is known, and snowfall after that.
      final windSlot = !seen.contains('s:wind') && (seen.contains('c') || (options.positionless && !windKnown));
      key = windSlot ? 's:wind' : 's:snow';
    }
    // L and l are one field, luminosity.
    if (letter == 'l') key = 'L';
    if (width != null) {
      if (seen.contains(key)) break;
      if (letter == 'c' && windKnown) break;
      if (key == 's:snow') {
        // Snowfall is three characters, which may include one decimal point ("A decimal point
        // is allowed for non-integer values", APRS12c ch. 12), so s.50 is 0.5 inches. Otherwise
        // a run of dots, read up to the field's width, is an unknown snowfall.
        final v = _slice(s, j + 1, j + 4);
        if (RegExp(r'^[0-9.]{3}$').hasMatch(v) && RegExp(r'[0-9]').hasMatch(v) && !RegExp(r'\..*\.').hasMatch(v)) {
          w.snow24hIn = double.parse(v);
          seen.add(key);
          j += 4;
          continue;
        }
        // Exactly three spaces is a snowfall sent as unknown, as for any other field.
        if (v == '   ') {
          seen.add(key);
          j += 4;
          continue;
        }
        // Only a run of dots may be shorter than three, and only when no digit follows it: s..6 is
        // not a field, so the fields end there.
        final dots = RegExp(r'^\.{1,3}').firstMatch(v)?.group(0);
        if (dots == null || (dots.length < 3 && isDigit(_charAt(v, dots.length)))) break;
        if (dots.length != 3) defects.add('non-standard-weather-field-width');
        seen.add(key);
        j += 1 + dots.length;
        continue;
      }
      var run = weatherValueRun(s, j + 1, width, letter == 't');
      if (run.isEmpty) break;
      if (run.length >= width + 2) {
        // Digits that run on by two or more: a value out of range, dropped, when the run is
        // followed by the end of the field or by a defined field it goes on to read. Anything
        // else keeps the older rule: the field at its width, the rest left for the comment.
        final after = j + 1 + run.length;
        if (after >= s.length ||
            (options.endsAt?.contains(after) ?? false) ||
            definedFieldAt(s, after, {...seen, key}, windKnown, options.positionless)) {
          defects.add('out-of-range-value');
          seen.add(key);
          j = after;
          continue;
        }
        run = run.substring(0, width);
      }
      if (run.length != width) defects.add('non-standard-weather-field-width');
      seen.add(key);
      j += 1 + run.length;
      final unknown = RegExp(r'^(?:\.+| +)$').hasMatch(run);
      if (unknown) continue;
      final v = double.parse(run);
      switch (letter == 's' ? key : letter) {
        case 'c':
          if (v > 360) {
            defects.add('out-of-range-value');
          } else {
            w.windDirectionDegrees = v;
          }
          break;
        case 's:wind':
          w.windSpeedMph = v;
          break;
        case 'g':
          w.windGustMph = v;
          break;
        case 't':
          w.temperatureF = v;
          break;
        case 'r':
          w.rain1hIn = v / 100;
          break;
        case 'p':
          w.rain24hIn = v / 100;
          break;
        case 'P':
          w.rainMidnightIn = v / 100;
          break;
        case 'h':
          if (v > 100) {
            defects.add('out-of-range-value');
          } else {
            w.humidityPercent = v == 0 ? 100 : v;
          }
          break;
        case 'b':
          w.pressureMbar = v / 10;
          break;
        case 'L':
          w.luminosityWM2 = v;
          break;
        case 'l':
          w.luminosityWM2 = v + 1000;
          break;
        case '#':
          w.rainRaw = v;
          break;
      }
      continue;
    }
    if (isLetter(letter)) {
      final m = RegExp(r'[0-9.-]{2,}').matchAsPrefix(s, j + 1);
      if (m != null && isDigit(m.group(0)![m.group(0)!.length - 1])) {
        extra.add(ExtraWeatherField(letter: letter, value: m.group(0)!));
        j += 1 + m.group(0)!.length;
        continue;
      }
    }
    break;
  }
  if (extra.isNotEmpty) w.extra = extra;
  final hasDirection = seen.contains('c');
  final hasSpeed = seen.contains('s:wind');
  final windFromFields = hasDirection || hasSpeed;
  if (options.positionless) {
    for (final code in defects) {
      ctx.tolerate(code);
    }
    if (!hasDirection || !hasSpeed || !seen.contains('g') || !seen.contains('t')) {
      ctx.tolerate('incomplete-weather');
    }
  } else {
    // The wind is decided where the DDD/SSS extension belongs, before any field. After a
    // compressed position whose cs bytes carry none, the wind is unknown, never missing.
    if (!windKnown) {
      if (windFromFields) ctx.tolerate('wind-fields-instead-of-extension');
      if (!options.compressed && !(hasDirection && hasSpeed)) ctx.tolerate('incomplete-weather');
    }
    for (final code in defects) {
      ctx.tolerate(code);
    }
    if (!seen.contains('g') || !seen.contains('t')) ctx.tolerate('incomplete-weather');
  }
  return WeatherParse(weather: w, end: j, windFromFields: windFromFields);
}

final RegExp SOFTWARE_UNIT_RE = RegExp(r'^([A-Za-z])([A-Za-z0-9_-]{2,4})$');

/// Text that starts like a field is not a software type and unit: a letter APRS12c defines followed
/// by a digit, or `t` followed by `-` and a digit (vectors interpretations.md, "Text after the
/// weather fields that starts like a field").
final RegExp LIKE_A_FIELD_RE = RegExp(r'^(?:[csgtrpPhbLl][0-9]|t-[0-9])');

class _WeatherTail {
  String? comment;
  CommentTelemetry? telemetry;
}

/// The software type and unit after the weather fields, or the weather comment. A position's
/// base-91 telemetry and `!DAO!` are lifted out first, and one leading delimiter is dropped from its
/// comment; a positionless report has no position for them to belong to, so it keeps them, and its
/// delimiter, in its comment.
_WeatherTail _weatherTail(
  DecodeContext ctx,
  Weather w,
  String rest,
  bool positioned, [
  void Function(DaoFound?)? liftedDao,
]) {
  final lifted = positioned ? liftTelemetryAndDao(rest) : PreLifted(rest: rest);
  final out = _WeatherTail();
  if (lifted.telemetry != null) out.telemetry = lifted.telemetry;
  // Elements lifted out of the comment are met before the text left over is judged.
  liftedDao?.call(lifted.dao);
  var text = stripLifts(lifted.rest);
  if (text.isEmpty) return out;
  // The software type and unit stand whole in one piece of the text.
  final pieces = lifted.rest.split(RegExp('[\u0100\u0101]+')).where((p) => p.isNotEmpty).toList();
  final m = pieces.length == 1 ? SOFTWARE_UNIT_RE.firstMatch(text) : null;
  if (m != null && !RegExp(r'^[0-9]+$').hasMatch(m.group(2)!) && !LIKE_A_FIELD_RE.hasMatch(text)) {
    w.software = m.group(1);
    w.unit = m.group(2);
    return out;
  }
  ctx.tolerate('weather-comment');
  if (positioned && (_charAt(text, 0) == ' ' || _charAt(text, 0) == '/')) text = text.substring(1);
  if (text.isNotEmpty) out.comment = text;
  return out;
}

class PositionlessWeatherResult {
  Weather weather;
  String? comment;

  PositionlessWeatherResult({required this.weather, this.comment});
}

/// Parses a positionless weather report's fields and tail from `j`.
PositionlessWeatherResult parsePositionlessWeather(DecodeContext ctx, String s, int j) {
  final parsed = _parseWeatherFields(
    ctx,
    s,
    j,
    _WeatherFieldOptions(wind: WindStart(present: false), positionless: true),
  );
  final tail = _weatherTail(ctx, parsed.weather, _slice(s, parsed.end), false);
  final out = PositionlessWeatherResult(weather: parsed.weather);
  if (tail.comment != null) out.comment = ctx.text(tail.comment!);
  return out;
}

// ---- after the position: extension, weather or comment

/// What follows a position, decoded into the fields.
PositionedFields decodeAfterPosition(DecodeContext ctx, String s, int i, RawPosition pos) {
  final f = PositionedFields(latitude: pos.latitude, longitude: pos.longitude, symbol: pos.symbol);
  if (pos.ambiguity > 0) f.ambiguity = pos.ambiguity;
  if (pos.compressed) {
    f.compressed = true;
    if (pos.compression != null) f.compression = pos.compression;
  }
  if (pos.symbol.code == '_') {
    decodeWeatherAfterPosition(ctx, s, i, pos, f);
  } else {
    decodeExtensionAndComment(ctx, s, i, pos, f);
  }
  return f;
}

/// Applies a `!DAO!` to the fields.
void applyDao(DecodeContext ctx, PositionedFields f, RawPosition pos, DaoFound? dao) {
  if (dao == null) return;
  f.dao = dao.dao;
  if (pos.compressed) return;
  if (pos.ambiguity > 0) {
    ctx.tolerate('dao-with-ambiguity');
    return;
  }
  final lat = (pos.latSouth ? -1 : 1) * (pos.latDegrees + (pos.latMinutes + dao.latAdd) / 60);
  final lon = (pos.lonWest ? -1 : 1) * (pos.lonDegrees + (pos.lonMinutes + dao.lonAdd) / 60);
  f.latitude = lat;
  f.longitude = lon;
}

void decodeExtensionAndComment(DecodeContext ctx, String s, int i, RawPosition pos, PositionedFields f) {
  var extensionFound = false;
  if (pos.compressed) {
    if (pos.csCourse != null) {
      f.courseDegrees = pos.csCourse;
      f.speedKnots = pos.csSpeedKnots!;
    } else if (pos.csRangeMiles != null) {
      f.rangeMiles = pos.csRangeMiles;
      extensionFound = true;
    } else if (pos.csAltitudeFeet != null) {
      f.altitudeFeet = pos.csAltitudeFeet;
    }
  } else {
    final isArea = pos.symbol.table == '\\' && pos.symbol.code == 'l';
    final t = _slice(s, i, i + 7);
    final cs = CSE_SPD_RE.firstMatch(t);
    Match? area;
    if (isArea) area = RegExp(r'^([0-9])([0-9]{2})(/[0-9]|1[0-5])([0-9]{2})').firstMatch(t);
    if (area != null) {
      final colorCode = area.group(3)!.startsWith('/') ? int.parse(area.group(3)![1]) : int.parse(area.group(3)!);
      f.area = AreaObject(
        shape: AREA_SHAPES[int.parse(area.group(1)!)],
        color: AREA_COLORS[colorCode],
        latOffset: int.parse(area.group(2)!),
        lonOffset: int.parse(area.group(4)!),
      );
      i += 7;
    } else if (cs != null) {
      final course = threeDigits(cs.group(1));
      final speed = threeDigits(cs.group(2));
      if (course != null) {
        if (course > 360) {
          ctx.tolerate('out-of-range-value');
        } else {
          f.courseDegrees = course;
        }
      }
      if (speed != null) f.speedKnots = speed;
      i += 7;
      if (pos.symbol.table == '/' && pos.symbol.code == '\\') {
        final df = RegExp(r'^/([0-9]{3})/([0-9])([0-9])([0-9])').firstMatch(_slice(s, i, i + 8));
        if (df != null) {
          // The bearing is degrees: one over 360 drops the whole /BRG/NRQ, as a course over 360 is dropped.
          if (int.parse(df.group(1)!) > 360) {
            ctx.tolerate('out-of-range-value');
          } else {
            f.dfBearing = DfBearing(
              bearingDegrees: int.parse(df.group(1)!),
              number: int.parse(df.group(2)!),
              range: int.parse(df.group(3)!),
              quality: int.parse(df.group(4)!),
            );
          }
          i += 8;
        }
      }
      // An overlay (0-9, A-Z) stands for the alternate table, so an overlaid @ is the hurricane symbol.
      if (pos.symbol.code == '@' && RegExp(r'^[/\\0-9A-Z]$').hasMatch(pos.symbol.table)) {
        final storm = parseStorm(_slice(s, i));
        if (storm != null) {
          f.storm = storm.storm;
          i += storm.length;
        }
      }
    } else {
      final ext = extensionAt(s, i);
      if (ext != null) {
        if (ext.phg != null) f.phg = ext.phg;
        if (ext.rangeMiles != null) f.rangeMiles = ext.rangeMiles;
        if (ext.dfs != null) f.dfs = ext.dfs;
        i += ext.length;
        extensionFound = true;
      }
    }
  }
  final areaLine = f.area != null && (f.area!.shape == 'line-down-right' || f.area!.shape == 'line-down-left');
  final lifted = liftComment(
    ctx,
    _slice(s, i),
    LiftOptions(extensionFound: extensionFound, symbol: pos.symbol, areaLine: areaLine),
  );
  // The !DAO! is structure, so it is judged before the text's encoding.
  applyDao(ctx, f, pos, lifted.dao);
  applyLifted(ctx, f, lifted);
}

void applyLifted(DecodeContext ctx, PositionedFields f, Lifted lifted) {
  if (lifted.altitudeFeet != null) f.altitudeFeet = lifted.altitudeFeet;
  if (lifted.phg != null) f.phg = lifted.phg;
  if (lifted.rangeMiles != null) f.rangeMiles = lifted.rangeMiles;
  if (lifted.dfs != null) f.dfs = lifted.dfs;
  if (lifted.corridorWidthMiles != null && f.area != null) {
    f.area = AreaObject(
      shape: f.area!.shape,
      color: f.area!.color,
      latOffset: f.area!.latOffset,
      lonOffset: f.area!.lonOffset,
      corridorWidthMiles: lifted.corridorWidthMiles,
    );
  }
  if (lifted.telemetry != null) f.telemetry = lifted.telemetry;
  if (lifted.frequency != null) f.frequency = lifted.frequency;
  if (lifted.signpost != null) f.signpost = ctx.text(lifted.signpost!);
  if (lifted.rest.isNotEmpty) {
    final text = ctx.text(lifted.rest);
    if (text.isNotEmpty) f.comment = text;
  }
}

const Map<String, String> STORM_TYPES = {'TS': 'tropical-storm', 'HC': 'hurricane', 'TD': 'tropical-depression'};

class StormParse {
  final Storm storm;
  final int length;
  StormParse(this.storm, this.length);
}

StormParse? parseStorm(String s) {
  // Each field is digits (vectors object-item/storm-data-with-a-space-in-a-field-is-text).
  final m = RegExp(
    r'^/(TS|HC|TD)/([0-9]{3})\^([0-9]{3})/([0-9]{4})>([0-9]{3})&([0-9]{3})(?:%([0-9]{3}))?',
  ).firstMatch(s);
  if (m == null) return null;
  int? numOf(String? v) => v != null && RegExp(r'^[0-9]+$').hasMatch(v) ? int.parse(v) : null;
  final storm = Storm(
    type: STORM_TYPES[m.group(1)!]!,
    sustainedWindKnots: numOf(m.group(2)),
    gustKnots: numOf(m.group(3)),
    centralPressureMbar: numOf(m.group(4)),
    hurricaneRadiusNm: numOf(m.group(5)),
    tropicalStormRadiusNm: numOf(m.group(6)),
    wholeGaleRadiusNm: numOf(m.group(7)),
  );
  return StormParse(storm, m.group(0)!.length);
}

final CompressionType DEFAULT_COMPRESSION = CompressionType(fix: 'current', source: 'other', origin: 'software');

void decodeWeatherAfterPosition(DecodeContext ctx, String s, int i, RawPosition pos, PositionedFields f) {
  final wind = WindStart(present: false);
  var windFromCs = false;
  if (pos.compressed && pos.csCourseRaw != null) {
    wind.present = true;
    windFromCs = true;
    wind.direction = pos.csCourseRaw;
    wind.speedMph = pos.csSpeedKnots! * KNOTS_TO_MPH;
  } else if (pos.compressed && pos.csAltitudeFeet != null) {
    f.altitudeFeet = pos.csAltitudeFeet;
  } else if (pos.compressed && pos.csRangeMiles != null) {
    f.rangeMiles = pos.csRangeMiles;
  }
  final ext = CSE_SPD_RE.firstMatch(_slice(s, i, i + 7));
  var windFromExtension = false;
  if (ext != null) {
    if (pos.compressed) ctx.tolerate('wind-extension-after-compressed');
    wind.present = true;
    windFromExtension = true;
    wind.direction = null;
    wind.speedMph = null;
    final dir = threeDigits(ext.group(1));
    final spd = threeDigits(ext.group(2));
    if (dir != null) {
      if (dir > 360) {
        ctx.tolerate('out-of-range-value');
      } else {
        wind.direction = dir;
      }
    }
    if (spd != null) wind.speedMph = spd;
    i += 7;
  }
  // The weather text ends where a trailing element lifted first begins (telemetry, a !DAO!).
  final endsAt = liftTelemetryAndDao(_slice(s, i)).removed.map((r) => r[0] + i).toList();
  final parsed = _parseWeatherFields(
    ctx,
    s,
    i,
    _WeatherFieldOptions(wind: wind, positionless: false, compressed: pos.compressed, endsAt: endsAt),
  );
  final tail = _weatherTail(ctx, parsed.weather, _slice(s, parsed.end), true, (dao) {
    applyDao(ctx, f, pos, dao);
  });
  f.weather = parsed.weather;
  if (pos.compressed && pos.csBlank && !windFromCs) {
    final hasWind = parsed.weather.windDirectionDegrees != null || parsed.weather.windSpeedMph != null;
    if (hasWind && (windFromExtension || parsed.windFromFields)) f.compression = DEFAULT_COMPRESSION;
  }
  if (tail.telemetry != null) f.telemetry = tail.telemetry;
  if (tail.comment != null) {
    final text = ctx.text(tail.comment!);
    if (text.isNotEmpty) f.comment = text;
  }
}

// ---- Mic-E status text

class LiftMicEResult {
  final Lifted lifted;
  const LiftMicEResult(this.lifted);
}

/// Lifts the elements out of Mic-E status text after its type code, altitude and locator.
LiftMicEResult liftMicEComment(
  DecodeContext ctx,
  String text,
  AprsSymbol symbol,
  ExtensionFound? extension,
  PreLifted pre, [
  bool atStart = true,
]) {
  final options = extension != null
      ? LiftOptions(extensionFound: true, extension: extension, symbol: symbol, pre: pre)
      : LiftOptions(extensionFound: false, extensionAtStart: atStart, symbol: symbol, pre: pre);
  return LiftMicEResult(liftComment(ctx, text, options));
}

/// Applies lifted comment elements to fields (Mic-E).
void applyLiftedTo(DecodeContext ctx, PositionedFields f, Lifted lifted) {
  applyLifted(ctx, f, lifted);
}
