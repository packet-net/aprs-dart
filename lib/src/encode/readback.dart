// The read-back (vectors README, Rules, Read-back): the one comparison every encoder ends with.
// The bytes written are decoded, leniently, under a well-formed header, and compared with the data
// given: no warning or error, an info only from a short list, and every field of the neutral
// data form equal at every depth in both directions, with exactly three allowances: a number its
// form holds in steps is the value given rounded once to the step of the form written; a value the
// form must carry where the data leaves it out; empty and absent are one value.
//
// This file is the whole comparison. Nothing decides whether it runs, and it does not know which
// field writer produced the bytes: it reads them.

import 'dart:convert';
import 'dart:math' as math;

import '../bytes.dart';
import '../decode/index.dart';
import '../decode/positioned.dart';
import '../diagnostics.dart';
import '../neutral.dart';
import '../types.dart';
import './common.dart';

/// A way the written data would read back differently, with the refusal code it earns.
class Problem implements Coded {
  @override
  final String code;
  final String text;
  const Problem(this.code, this.text);

  @override
  String toString() => '$code: $text';
}

Problem problem(String code, String text) {
  return Problem(code, text);
}

/// The infos a decode may carry and still match, each only on the form the rules attach it to:
/// `obsolete-format` on a positionless weather report, raw weather, raw NMEA, a Maidenhead beacon and
/// Mic-E Rev 0 telemetry; `mic-e-missing-device-type` on Mic-E status text with no type code;
/// `invalid-query` and `invalid-telemetry-metadata` on a message the rules read as a plain message.
/// Any other info, or one of these on another form, is a change.
const Map<String, Set<String>> _allowedInfos = {
  'obsolete-format': {'weather', 'raw-weather', 'nmea', 'maidenhead-beacon', 'mic-e'},
  'mic-e-missing-device-type': {'mic-e'},
  'invalid-query': {'message'},
  'invalid-telemetry-metadata': {'message'},
};

/// Fields that hold free text; one that reads back changed or lost is text that read as something else.
const Set<String> _freeTextFields = {
  'comment',
  'text',
  'data',
  'project',
  'software',
  'unit',
  'names',
  'units',
  'extra',
  'status',
};

/// The fields an NMEA sentence determines: left out of the data, they are the sentence's own.
const Set<String> _nmeaFields = {
  'has_checksum',
  'latitude',
  'longitude',
  'fix',
  'course_degrees',
  'speed_knots',
  'altitude_m',
  'time',
  'waypoint',
};

/// Numbers that agree within 1e-9, relative to the larger (absolute below 1).
bool sameNumber(num a, num b) {
  final da = a.toDouble();
  final db = b.toDouble();
  final scale = math.max(da.abs(), db.abs());
  return (da - db).abs() <= 1e-9 * (scale >= 1 ? scale : 1);
}

bool _isNegative(num v) => v < 0 || (v == 0 && v.isNegative);

// ---- the value a number reads back as: the value given, rounded once to the step of the form written

/// A coordinate as the form written holds it, read from the decode (compressed, ambiguity, `!DAO!`).
num coordinate(num value, Map<String, dynamic> level, bool latitude) {
  if (level['compressed'] == true) {
    const max = 91 * 91 * 91 * 91 - 1;
    final scale = latitude ? 380926 : 190463;
    final steps = math.min(
      max,
      math.max(0, nearest(scale * (latitude ? 90.0 - value.toDouble() : 180.0 + value.toDouble()))),
    );
    return latitude ? 90 - steps / scale : -180 + steps / scale;
  }
  final negative = _isNegative(value);
  final abs = value.toDouble().abs();
  final a = level['ambiguity'];
  final ambiguity = a is num ? a : 0;
  if (ambiguity > 0) {
    // The centre of the box that holds the value: cut, never rounded first.
    late num centre;
    if (ambiguity >= 4) {
      centre = jsFloor(abs + 1e-6) + 0.5;
    } else {
      const boxes = [10, 100, 1000];
      final idx = ambiguity.toInt() - 1;
      if (isWholeNumber(ambiguity) && idx >= 0 && idx < boxes.length) {
        final box = boxes[idx];
        centre = (jsFloor((abs * 6000) / box + 1e-6) * box + box / 2) / 6000;
      } else {
        centre = double.nan;
      }
    }
    return negative ? -centre : centre;
  }
  final dao = level['dao'];
  final precision = dao is Map ? dao['precision'] : null;
  // Steps of a minute: hundredths, or a `!DAO!`'s thousandths or ninety-firsts of a hundredth.
  final perMinute = precision == 'thousandths'
      ? 1000
      : precision == 'base91'
      ? 9100
      : 100;
  final degrees = jsFloor(abs + 1e-9);
  final minutes = math.max<num>(0, (abs - degrees) * 60);
  final rounded = degrees + nearest(minutes * perMinute) / perMinute / 60;
  return negative ? -rounded : rounded;
}

/// A GGA altitude in the cs bytes: 1.002^cs feet, the nearest value they hold (1 foot for 1 foot or less), and whether that is exact.
({num value, bool exact}) csAltitude(num feet) {
  final feetValue = feet.toDouble();
  final v = feetValue <= 1 ? 0 : nearest(math.log(feetValue) / math.log(1.002));
  final value = math.pow(1.002, v);
  return (value: value, exact: (value - feetValue).abs() <= 1e-9 * feetValue.abs());
}

num altitude(num feet, Map<String, dynamic> level, AprsData? levelData) {
  if (level['type'] == 'mic-e') {
    // In a /A= whole feet; in the Mic-E bytes whole metres, compared in feet.
    if (levelData is MicEReport && levelData.altitudeInComment) return nearest(feet);
    return nearest(feet.toDouble() * METRES_PER_FOOT) / METRES_PER_FOOT;
  }
  final comp = level['compression'];
  final source = comp is Map ? comp['source'] : null;
  if (level['compressed'] == true && source == 'gga') {
    final cs = csAltitude(feet);
    // A compressed weather report has no comment to hold a /A=: the cs value alone. Otherwise the
    // cs bytes when they hold the value exactly, else the /A= that wins, in whole feet.
    if (level['weather'] != null) return cs.value;
    return cs.exact ? feet : nearest(feet);
  }
  return nearest(feet);
}

num snowfall(num inches) {
  final v = inches.toDouble();
  final hundredths = nearest(v * 100);
  if (hundredths < 100) return hundredths / 100;
  final tenths = nearest(v * 10);
  if (tenths < 100) return tenths / 10;
  return nearest(v);
}

num weatherValue(String key, num v, Map<String, dynamic> level) {
  final compressed = level['compressed'] == true;
  switch (key) {
    case 'wind_direction_degrees':
      // In the cs bytes: 4-degree steps, and north reads back as 0.
      return compressed ? (jsRemainder(nearest(v.toDouble() / 4), 90) * 4) : nearest(v.toDouble());
    case 'wind_speed_mph':
      return compressed
          ? (math.pow(1.08, nearest(math.log(v.toDouble() / KNOTS_TO_MPH + 1) / math.log(1.08))) - 1) * KNOTS_TO_MPH
          : nearest(v.toDouble());
    case 'rain_1h_in':
    case 'rain_24h_in':
    case 'rain_midnight_in':
      return nearest(v.toDouble() * 100) / 100;
    case 'pressure_mbar':
      return nearest(v.toDouble() * 10) / 10;
    case 'snow_24h_in':
      return snowfall(v.toDouble());
    default:
      return nearest(v.toDouble());
  }
}

/// What a number reads back as: the value, and whether it is compared within 1e-9 (a number with no step) or exactly (an integer or a code).
class _ReadsBack {
  final num value;
  final bool within;
  const _ReadsBack(this.value, this.within);
}

_ReadsBack _exactly(num v) => _ReadsBack(v, false);
_ReadsBack _asGiven(num v) => _ReadsBack(v, true);
_ReadsBack _rounded(num v) => _ReadsBack(v, true);

/// What a number given reads back as, by the form the decode shows was written. `path` is relative to
/// the level. Only the step fields the Encoding rule lists are rounded; a number without steps is
/// compared within 1e-9, and every other number, a whole-unit or code field, exactly as it was given.
_ReadsBack _readsBackAs(List<String> path, num v, Map<String, dynamic> level, AprsData? levelData) {
  final type = level['type'];
  // Numbers without steps: compared as they are.
  if (type == 'nmea' || type == 'telemetry' || type == 'telemetry-coefficients') return _asGiven(v);
  if (type == 'agrelo-df') return path.isNotEmpty && path[0] == 'bearing_degrees' ? _rounded(nearest(v)) : _exactly(v);
  if (type == 'query') {
    if (path.isEmpty || path[0] != 'footprint') return _exactly(v);
    return path.length > 1 && path[1] == 'radius_miles' ? _rounded(nearest(v)) : _asGiven(v);
  }
  final positioned = type == 'position' || type == 'object' || type == 'item' || type == 'mic-e';
  if (positioned && path.length == 1) {
    switch (path[0]) {
      case 'latitude':
        return _rounded(coordinate(v, level, true));
      case 'longitude':
        return _rounded(coordinate(v, level, false));
      case 'course_degrees':
        // In the cs bytes: 4-degree steps, and north reads back as 360.
        if (level['compressed'] == true) {
          final c = jsRemainder(nearest(v.toDouble() / 4), 90) * 4;
          return _rounded(c == 0 ? 360 : c);
        }
        return _rounded(nearest(v.toDouble()));
      case 'speed_knots':
        return _rounded(
          level['compressed'] == true
              ? math.pow(1.08, nearest(math.log(v.toDouble() + 1) / math.log(1.08))) - 1
              : nearest(v.toDouble()),
        );
      case 'altitude_feet':
        return _rounded(altitude(v, level, levelData));
      case 'range_miles':
        return _rounded(
          level['compressed'] == true
              ? 2 * math.pow(1.08, nearest(math.log(v.toDouble() / 2) / math.log(1.08)))
              : nearest(v.toDouble()),
        );
      default:
        return _exactly(v);
    }
  }
  if ((positioned || type == 'weather') && path.isNotEmpty && path[0] == 'weather' && path.length == 2) {
    return _rounded(weatherValue(path[1], v, level));
  }
  if (positioned && path.length > 1 && path[0] == 'frequency' && path[1] == 'mhz') {
    final freq = level['frequency'];
    final resolution = (freq is Map && freq['ten_khz_resolution'] == true) ? 100 : 1000;
    return _rounded(nearest(v.toDouble() * resolution) / resolution);
  }
  return _exactly(v);
}

// ---- the comparison

class _Level {
  /// The decode, in the neutral form, of the data this level holds.
  final Map<String, dynamic> got;

  /// The decoded data itself, for what the neutral form does not carry.
  final AprsData? data;

  /// How this level is named in a problem: empty at the top, `packet.data.` inside a third-party packet.
  final String prefix;
  const _Level(this.got, this.data, this.prefix);
}

Map<String, dynamic> _asMap(Object? v) {
  if (v is Map) {
    return v.map<String, dynamic>((k, val) => MapEntry(k.toString(), val));
  }
  return <String, dynamic>{};
}

/// Compares `want` with `got` at `path`, which is relative to the level they are in.
void _walk(Object? want, Object? got, List<String> path, _Level level, List<Problem> out) {
  String name([String? extra]) {
    final parts = <String>[...path, ?extra];
    final n = level.prefix + parts.join('.');
    return n.isEmpty ? 'the data' : n;
  }

  if (want is num && got is num) {
    // A number that is not a number is refused wherever it is, never compared as absent.
    if (!want.isFinite) {
      out.add(problem('not-a-number', '${name()} is not a number'));
      return;
    }
    final expected = _readsBackAs(path, want, level.got, level.data);
    if (!(expected.within ? sameNumber(expected.value, got) : expected.value == got)) {
      out.add(
        problem(
          level.got['type'] == 'nmea' ? 'invalid-nmea' : 'does-not-read-back',
          '${name()} would read back as ${numberString(got)}, not ${numberString(expected.value)}',
        ),
      );
    }
    return;
  }
  if (want is List && got is List) {
    if (want.length != got.length) {
      out.add(problem('text-reads-as-field', '${name()} would have ${got.length} items, not ${want.length}'));
    } else {
      for (var i = 0; i < want.length; i++) {
        _walk(want[i], got[i], [...path, '$i'], level, out);
      }
    }
    return;
  }
  if (want is Map && got is Map) {
    final keys = <String>{...want.keys.map((k) => k.toString()), ...got.keys.map((k) => k.toString())};
    for (final k in keys) {
      if (k == 'diagnostics' && path.length == 1 && path[0] == 'packet') {
        _innerDiagnostics(want[k], got[k], name(k), out);
      } else if (!want.containsKey(k)) {
        if (_valueTheFormMustCarry(k, want, got, path, level)) continue;
        out.add(problem('text-reads-as-field', '${name(k)} would appear'));
      } else if (!got.containsKey(k)) {
        out.add(
          problem(
            _freeTextFields.contains(k) ? 'text-reads-as-field' : 'does-not-read-back',
            '${name(k)} would be lost',
          ),
        );
      } else if (k == 'data' && path.length == 1 && path[0] == 'packet' && want[k] is Map && got[k] is Map) {
        // A third-party packet's inner data is a level of its own, with its own form to read.
        final d = level.data;
        final inner = d is ThirdParty ? d.packet.data : null;
        _walk(want[k], got[k], const [], _Level(_asMap(got[k]), inner, '${level.prefix}packet.data.'), out);
      } else {
        _walk(want[k], got[k], [...path, k], level, out);
      }
    }
    return;
  }
  if (want != got) {
    out.add(problem('text-reads-as-field', '${name()} would read back as ${jsonEncode(got)}, not ${jsonEncode(want)}'));
  }
}

/// A third-party packet's inner warnings and errors are data, compared as a multiset: one the data
/// gives and the bytes do not read back with has no form (`value-has-no-form`), one the bytes read
/// back with and the data does not give is text that reads as something else.
void _innerDiagnostics(Object? want, Object? got, String name, List<Problem> out) {
  final left = got is List ? got.map((x) => x.toString()).toList() : <String>[];
  for (final d in want is List ? want : const <Object?>[]) {
    final ds = d.toString();
    final i = left.indexOf(ds);
    if (i >= 0) {
      left.removeAt(i);
    } else {
      out.add(problem('value-has-no-form', '$name gives $ds, which the written bytes would not read back with'));
    }
  }
  for (final d in left) {
    out.add(problem('text-reads-as-field', '$name would read back with $d, which the data does not give'));
  }
}

/// Allowance (2): a value the form must carry where the data leaves it out. Only at the top of a level.
bool _valueTheFormMustCarry(String key, Map want, Map got, List<String> path, _Level level) {
  if (path.isNotEmpty) return false;
  switch (level.got['type']) {
    case 'nmea':
      return _nmeaFields.contains(key);
    case 'mic-e':
      return key == 'speed_knots' && got[key] == 0;
    default:
      // The default compression type (current fix, other source, software), exactly, on a report whose cs bytes carry a value.
      final c = got[key];
      return key == 'compression' &&
          want['compressed'] == true &&
          c is Map &&
          c['fix'] == 'current' &&
          c['source'] == 'other' &&
          c['origin'] == 'software';
  }
}

/// Where the written data would read back differently from the data given.
List<Problem> compareData(Neutral want, Neutral got, AprsData? data) {
  final out = <Problem>[];
  _walk(want, got, const [], _Level(got, data, ''), out);
  return out;
}

/// A third-party packet's neutral data without its inner packets' `info` diagnostics, which are not
/// compared, given or decoded. A warning or an error in an inner packet is a field like any other: the
/// data given has it or the read-back does not match (a decoded packet re-encoded keeps its own).
Neutral withoutInnerInfo(Neutral n) {
  final packet = n['packet'];
  if (n['type'] != 'third-party' || packet is! Map) return n;
  final copy = Map<String, dynamic>.from(packet);
  final diags = copy['diagnostics'];
  if (diags is List) {
    // Warnings and errors are data, compared as a multiset: their order carries nothing.
    final kept = diags.map((d) => d.toString()).where((d) => !d.startsWith('info:')).toList()..sort();
    if (kept.isNotEmpty) {
      copy['diagnostics'] = kept;
    } else {
      copy.remove('diagnostics');
    }
  }
  final data = copy['data'];
  if (data is Map) copy['data'] = withoutInnerInfo(Map<String, dynamic>.from(data));
  final out = Map<String, dynamic>.from(n);
  out['packet'] = copy;
  return out;
}

/// What a decode's diagnostics count against the bytes: any warning or error, and an info not listed for the form decoded (`type`).
List<Problem> diagnosticProblems(List<Diagnostic> diagnostics, String type) {
  return diagnostics
      .where((d) => d.severity != 'info' || !(_allowedInfos[d.code]?.contains(type) ?? false))
      .map((d) => problem('text-reads-as-field', 'it would read back with ${formatDiagnostic(d)}'))
      .toList();
}

/// The read-back: decodes the information field written (under a well-formed header, for Mic-E
/// the destination computed) and compares it with the data given. An empty list is a match.
List<Problem> readBack(AprsData data, String binary, String? destination) {
  final decoded = decodeInformation(binaryToBytes(binary), destination ?? DEFAULT_DESTINATION, ParseOptions.lenient);
  final problems = diagnosticProblems(decoded.diagnostics, decoded.data.type);
  if (decoded.data.type != data.type) {
    problems.add(problem('text-reads-as-field', 'it would read back as ${decoded.data.type}'));
    return problems;
  }
  final got = withoutInnerInfo(toNeutralData(decoded.data));
  final want = withoutInnerInfo(toNeutralData(data));
  final found = compareData(want, got, decoded.data);
  // Whatever differs in a sentence read back is a field that disagrees with it.
  if (data.type == 'nmea') {
    problems.addAll(found.map((p) => problem('invalid-nmea', p.text)));
  } else {
    problems.addAll(found);
  }
  return problems;
}

/// Whether data read from bytes is the data held, by the read-back's own comparison and its
/// allowances (a number its form holds in steps is the value rounded once), a third-party inner
/// packet's info diagnostics left out. Used where the held bytes are read under another header.
bool sameData(AprsData held, AprsData read) {
  return compareData(withoutInnerInfo(toNeutralData(held)), withoutInnerInfo(toNeutralData(read)), read).isEmpty;
}
