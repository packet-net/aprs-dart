// Encoding positions, objects, items and Mic-E reports, with their data extensions, weather and
// comment elements, in the canonical order: extension, frequency, signpost or corridor braces,
// altitude, comment, base-91 telemetry, !DAO! (vectors README, "Encoding"). Mic-E status text
// keeps its own order: extension, altitude, frequency, comment, telemetry, !DAO!, device suffix.

import 'dart:convert';
import 'dart:math' as math;

import '../decode/positioned.dart';
import '../deviceid.dart';
import '../types.dart';
import './common.dart';

const double _eps = 1e-9;
const double _cutTolerance = 1e-6;

/// Negative, or negative zero: a zero coordinate keeps its hemisphere as the sign of zero.
bool isNegative(num v) => v < 0 || (v == 0 && v.isNegative);

// ---- coordinates

class _Digits {
  final num degrees;

  /// Hundredths of a minute.
  final num hundredths;

  /// The `!DAO!` digit below the hundredths: 0-9 in thousandths, 0-90 in ninety-firsts.
  final num extra;
  const _Digits(this.degrees, this.hundredths, this.extra);
}

/// Degrees and hundredths of a minute, and the `!DAO!` digit below them.
_Digits _digitsOf(num value, String mode, [num ambiguity = 0]) {
  final abs = value.toDouble().abs();
  // The ambiguity cut takes F2's tolerance: a value within 1e-6 of the box edge above it, in the
  // box's units, is on that edge (vectors rulings, G2).
  var degrees = jsFloor(abs + ((mode == 'truncate' && ambiguity >= 4) ? _cutTolerance : _eps));
  final minutes = math.max<num>(0, (abs - degrees) * 60);
  num hundredths;
  num extra = 0;
  switch (mode) {
    case 'round':
      hundredths = nearest(minutes * 100);
      break;
    case 'truncate':
      // Hundredths of a minute in each box: a tenth, a minute, ten minutes, or a whole degree.
      final box = ambiguity >= 4
          ? 6000
          : ambiguity == 3
          ? 1000
          : ambiguity == 2
          ? 100
          : ambiguity == 1
          ? 10
          : 1;
      hundredths = ambiguity >= 4 ? 0 : jsFloor((minutes * 100) / box + (ambiguity > 0 ? _cutTolerance : _eps)) * box;
      break;
    case 'thousandths':
      final steps = nearest(minutes * 1000);
      hundredths = jsFloor(steps / 10);
      extra = jsRemainder(steps, 10);
      break;
    case 'base91':
      final steps = nearest(minutes * 9100);
      hundredths = jsFloor(steps / 91);
      extra = jsRemainder(steps, 91);
      break;
    default:
      hundredths = 0;
  }
  if (hundredths >= 6000) {
    degrees += 1;
    hundredths -= 6000;
  }
  return _Digits(degrees, hundredths, extra);
}

/// How a position's digits are found, given its ambiguity and `!DAO!`.
String _digitsMode(PositionedFields f) {
  if ((f.ambiguity ?? 0) > 0) return 'truncate';
  final precision = f.dao?.precision;
  return precision == 'thousandths' || precision == 'base91' ? precision! : 'round';
}

String _blank(String text, List<int> positions, int ambiguity) {
  final chars = text.split('');
  for (var k = 0; k < math.min(ambiguity, positions.length); k++) {
    chars[positions[positions.length - 1 - k]] = ' ';
  }
  return chars.join('');
}

class _PositionText {
  final String text;
  final num latExtra;
  final num lonExtra;
  const _PositionText(this.text, this.latExtra, this.lonExtra);
}

/// `ddmm.hhN/dddmm.hhW$`, with the `!DAO!` digits.
_PositionText _uncompressedPosition(PositionedFields f) {
  if (!(f.latitude >= -90 && f.latitude <= 90)) {
    flag(numberFault(f.latitude), 'latitude ${numberString(f.latitude)} is out of range');
  }
  if (!(f.longitude >= -180 && f.longitude <= 180)) {
    flag(numberFault(f.longitude), 'longitude ${numberString(f.longitude)} is out of range');
  }
  final given = f.ambiguity ?? 0;
  // A level outside 0-4 is refused; the position is written with none so the rest can be checked.
  final ambiguity = isWholeNumber(given) && given >= 0 && given <= 4 ? given.toInt() : 0;
  if (ambiguity != given) flag(numberFault(given), 'ambiguity is 0-4 digits');
  checkSymbol(f.symbol);
  final mode = _digitsMode(f);
  final lat = _digitsOf(f.latitude, mode, ambiguity);
  final lon = _digitsOf(f.longitude, mode, ambiguity);
  if (lat.degrees > 90 || (lat.degrees == 90 && lat.hundredths > 0)) {
    flag('value-out-of-range', 'latitude is out of range');
  }
  if (lon.degrees > 180 || (lon.degrees == 180 && lon.hundredths > 0)) {
    flag('value-out-of-range', 'longitude is out of range');
  }
  // An ambiguous position reads back as the middle of its square, which is past a pole or 180 degrees there.
  if (ambiguity > 0 && lat.degrees == 90) {
    flag('value-has-no-form', 'an ambiguous position at the pole has no form');
  }
  if (ambiguity > 0 && lon.degrees == 180) {
    flag('value-has-no-form', 'an ambiguous position at 180 degrees has no form');
  }
  final latMin = '${pad(jsFloor(lat.hundredths / 100), 2)}.${pad(jsRemainder(lat.hundredths, 100), 2)}';
  final lonMin = '${pad(jsFloor(lon.hundredths / 100), 2)}.${pad(jsRemainder(lon.hundredths, 100), 2)}';
  final latText =
      _blank('${pad(lat.degrees, 2)}$latMin', [2, 3, 5, 6], ambiguity) + (isNegative(f.latitude) ? 'S' : 'N');
  final lonText =
      _blank('${pad(lon.degrees, 3)}$lonMin', [3, 4, 6, 7], ambiguity) + (isNegative(f.longitude) ? 'W' : 'E');
  return _PositionText(latText + f.symbol.table + lonText + f.symbol.code, lat.extra, lon.extra);
}

const List<String> _sources = ['other', 'gll', 'gga', 'rmc'];
const List<String> _origins = [
  'compressed',
  'tnc-beacon-text',
  'software',
  'reserved3',
  'kpc3',
  'pico',
  'other-tracker',
  'digipeater-conversion',
];

final CompressionType DEFAULT_COMPRESSION = CompressionType(fix: 'current', source: 'other', origin: 'software');

String _typeByte(CompressionType c) {
  final source = _sources.indexOf(c.source);
  final origin = _origins.indexOf(c.origin);
  if (source < 0 || origin < 0 || (c.fix != 'old' && c.fix != 'current')) {
    flag('invalid-code', 'the compression type is not one APRS defines');
  }
  return fromCharCode(((c.fix == 'current' ? 1 : 0) << 5) + (source << 3) + origin + 33);
}

/// The compressed position; `cs` is the two cs bytes or `null` for none. Also gives the
/// `!DAO!` digits for it: a decoder does not apply them, so they are the ones a `!DAO!` of that
/// precision gives the position the bytes report, written uncompressed (vectors rulings, E2).
_PositionText _compressedPosition(PositionedFields f, String? cs, CompressionType? compression) {
  if (!(f.latitude >= -90 && f.latitude <= 90)) {
    flag(numberFault(f.latitude), 'latitude ${numberString(f.latitude)} is out of range');
  }
  if (!(f.longitude >= -180 && f.longitude <= 180)) {
    flag(numberFault(f.longitude), 'longitude ${numberString(f.longitude)} is out of range');
  }
  // NaN or an infinity is not-a-number at every check that catches it, this one included.
  final amb = f.ambiguity;
  if (amb != null && !amb.isFinite) {
    flag('not-a-number', 'ambiguity is not a number');
  } else if ((amb ?? 0) != 0) {
    flag('field-not-allowed', 'a compressed position cannot be ambiguous');
  }
  checkSymbol(f.symbol);
  var table = f.symbol.table;
  if (table.compareTo('0') >= 0 && table.compareTo('9') <= 0) {
    table = fromCharCode(jsCharCodeAt(table, 0) + 49); // 0-9 -> a-j
  }
  const max = 91 * 91 * 91 * 91 - 1;
  final y = math.min(max, math.max(0, nearest(380926.0 * (90.0 - f.latitude.toDouble()))));
  final x = math.min(max, math.max(0, nearest(190463.0 * (180.0 + f.longitude.toDouble()))));
  final tail = cs == null ? ' sT' : cs + _typeByte(compression ?? DEFAULT_COMPRESSION);
  final mode = _digitsMode(f);
  return _PositionText(
    table + base91(y, 4) + base91(x, 4) + f.symbol.code + tail,
    _digitsOf(90 - y / 380926, mode).extra,
    _digitsOf(x / 190463 - 180, mode).extra,
  );
}

class _GgaAltitude {
  final String cs;
  final bool exact;
  const _GgaAltitude(this.cs, this.exact);
}

/// A GGA altitude in the cs bytes: 1.002^cs feet, so the nearest value they hold (1 foot for 0 feet
/// or below), and whether that is exact. When it is not, a `/A=` altitude carries it and wins.
_GgaAltitude _ggaAltitude(num feet) {
  if (!feet.isFinite) flag('not-a-number', 'altitude is not a number');
  final v = feet <= 1 ? 0 : nearest(math.log(feet.toDouble()) / math.log(1.002));
  if (v > 91 * 91 - 1) flag('value-out-of-range', 'altitude is too high for the compressed format');
  final cs = fromCharCode(jsFloor(v / 91) + 33) + fromCharCode(jsRemainder(v, 91) + 33);
  return _GgaAltitude(cs, (math.pow(1.002, v) - feet.toDouble()).abs() <= 1e-9 * feet.toDouble().abs());
}

/// A course or wind direction in the cs bytes: 4 degree steps, rounded to the nearest (halves away
/// from zero), and one that rounds to 360 is c = 0, north (vectors rulings, E9).
String compressedDirection(num degrees) {
  return fromCharCode(jsRemainder(nearest(degrees / 4), 90) + 33);
}

/// A speed in knots in the cs bytes: 1.08^s - 1, the nearest s for any whole s, refused when that
/// s is outside the byte (0-90; 90 is `{`), so -0.03 knots is 0 and -0.3 is refused (vectors
/// rulings, G3).
String compressedSpeed(num knots, String what) {
  if (!knots.isFinite) {
    flag('not-a-number', '$what is not a number');
  } else if (!(knots > -1)) {
    flag(numberFault(knots), '$what has no compressed form');
  }
  final s = nearest(math.log(knots.toDouble() + 1) / math.log(1.08));
  if (s < 0) flag('value-out-of-range', '$what is negative');
  if (s > 90) flag('value-out-of-range', '$what is too high for the compressed format');
  return fromCharCode(s + 33);
}

/// A range in the cs bytes: `{` and 2 x 1.08^s miles, the nearest s for any whole s, refused when
/// that s is below 0, so 1.95 miles is 2 and 1.9 is refused (vectors rulings, G3).
String compressedRange(num miles) {
  if (!miles.isFinite) {
    flag('not-a-number', 'range is not a number');
  } else if (!(miles > 0)) {
    flag(numberFault(miles), 'a compressed range is at least 2 miles');
  }
  final s = nearest(math.log(miles.toDouble() / 2) / math.log(1.08));
  if (s < 0) flag('value-out-of-range', 'a compressed range is at least 2 miles');
  if (s > 90) flag('value-out-of-range', 'range is out of range for the compressed format');
  return '{${fromCharCode(s + 33)}';
}

// ---- data extensions and comment elements

String courseSpeed(num? course, num? speed, [String what = 'course']) {
  final c = course == null ? '...' : pad(whole(course, 0, 360, what), 3);
  final s = speed == null ? '...' : pad(whole(speed, 0, 999, 'speed'), 3);
  return '$c/$s';
}

String _heightChar(num h) {
  return fromCharCode(exact(h, 0, 78, 'height code') + 48);
}

String _rateChar(num r) {
  final v = exact(r, 1, 35, 'beacons per hour');
  return v <= 9 ? numberString(v) : fromCharCode(55 + v);
}

String altitudeText(num given) {
  if (!given.isFinite) flag('not-a-number', 'altitude is not a number');
  // Whole feet, the nearest (vectors rulings, F2).
  final feet = nearest(given);
  if (feet < 0) {
    if (feet < -99999) flag('value-out-of-range', 'altitude is out of range');
    return '/A=-${pad(-feet, 5)}';
  }
  if (feet > 999999) flag('value-out-of-range', 'altitude is out of range');
  return '/A=${pad(feet, 6)}';
}

String frequencyText(VoiceFrequency f) {
  final mhz = f.mhz;
  final mhzValue = mhz.toDouble();
  if (!(mhzValue >= 0)) flag(numberFault(mhz), 'the frequency is negative');
  String whole3;
  String fraction;
  final resolution = f.tenKhzResolution ? 100 : 1000;
  final scaled = nearest(mhzValue * resolution);
  final intPart = jsFloor(scaled / resolution);
  final fracPart = jsRemainder(scaled, resolution);
  fraction = pad(fracPart, f.tenKhzResolution ? 2 : 3);
  if (intPart < 1000) {
    whole3 = pad(intPart, 3);
  } else {
    MapEntry<String, int>? letter;
    for (final e in MICROWAVE_BASE.entries) {
      if (intPart >= e.value && intPart < e.value + 100) {
        letter = e;
        break;
      }
    }
    if (letter == null) flag('value-has-no-form', '${numberString(mhz)} MHz has no APRS frequency form');
    whole3 = letter != null ? letter.key + pad(intPart - letter.value, 2) : '';
  }
  var out = f.tenKhzResolution ? '$whole3.$fraction MHz' : '$whole3.${fraction}MHz';
  final tone = f.tone;
  if (tone != null) {
    final narrow = f.narrow == true;
    switch (tone) {
      case 'off':
        out += narrow ? ' toff' : ' Toff';
        break;
      case 'tone-burst':
        out += narrow ? ' l750' : ' 1750';
        break;
      default:
        final letter = tone == 'tone'
            ? 'T'
            : tone == 'ctcss'
            ? 'C'
            : tone == 'dcs'
            ? 'D'
            : refuse('invalid-code', 'unknown tone type');
        final toneValue = f.toneValue;
        if (toneValue == null) {
          flag('missing-field', 'a tone needs its value');
        } else {
          out += ' ${narrow ? letter.toLowerCase() : letter}${pad(exact(toneValue, 0, 999, 'tone'), 3)}';
        }
    }
  } else if (f.narrow) {
    flag('missing-field', 'narrow modulation is written with the tone');
  }
  final offsetKhz = f.offsetKhz;
  if (offsetKhz != null) {
    // JavaScript numbers are doubles; work in double to avoid 64-bit integer overflow.
    final off = offsetKhz.toDouble();
    // Out of range (or a fraction, never rounded) comes before the step: a whole-kHz offset that is
    // in range and not a multiple of 10 has no form.
    final inRange = off.isFinite && off.abs() <= 9990;
    final wholeKhz = isWholeNumber(off);
    num v = 0;
    if (wholeKhz && jsRemainder(off, 10) != 0) {
      if (inRange) {
        flag('value-has-no-form', 'the offset is in tens of kHz');
      } else {
        flag('value-out-of-range', 'the offset is out of range (0-999 tens of kHz)');
      }
    } else if (!off.isFinite) {
      flag('not-a-number', 'the offset ${numberString(offsetKhz)} is not a number');
    } else if (!wholeKhz) {
      flag('value-out-of-range', 'the offset ${numberString(offsetKhz)} kHz is not a whole number');
    } else {
      v = off.abs() / 10;
      if (v > 999) {
        flag('value-out-of-range', 'the offset ${numberString(offsetKhz)} kHz is out of range (0 to 9990)');
      }
    }
    out += ' ${off < 0 ? '-' : '+'}${pad(v, 3)}';
  }
  final range = f.range;
  if (range != null) {
    out += ' R${pad(exact(range, 0, 999, 'range'), 2)}${f.rangeKm ? 'k' : 'm'}';
  } else if (f.rangeKm) {
    flag('missing-field', 'range in km needs a range');
  }
  return out;
}

String telemetryText(CommentTelemetry t) {
  if (t.analog.length > 5) {
    flag('too-long', 'comment telemetry has 1-5 analog values');
  } else if (t.analog.isEmpty) {
    flag('malformed', 'comment telemetry has 1-5 analog values');
  }
  final digital = t.digital;
  if (digital != null && t.analog.length != 5) {
    flag('malformed', 'comment telemetry bits come after all five analog values');
  }
  String v(num n, String what) => base91(exact(n, 0, 8280, what), 2);
  var out = '|${v(t.sequence, 'telemetry sequence')}';
  for (final a in t.analog) {
    out += v(a, 'telemetry value');
  }
  // Eight binary channels; bits 9-13 are reserved.
  if (digital != null) out += base91(exact(digital, 0, 255, 'telemetry bits'), 2);
  return '$out|';
}

/// The `!DAO!`: its datum, and digits `latExtra` and `lonExtra` (from `digitsOf`), or zeros when
/// `applied` is false (an ambiguous position, whose digits say nothing finer).
String daoText(PositionedFields f, num latExtra, num lonExtra, bool applied) {
  final dao = f.dao!;
  final datum = dao.datum;
  if (!applied) flag('field-not-allowed', 'a !DAO! adds precision to a position that is ambiguous');
  if (RegExp(r'^[0-9]$').hasMatch(datum)) {
    // A local datum digit has no case to give a precision, so it only goes with spaces.
    if (dao.precision != 'none') flag('invalid-code', 'a !DAO! datum digit carries no added precision');
    return '!$datum  !';
  }
  if (!RegExp(r'^[A-Za-z]$').hasMatch(datum)) flag('invalid-code', 'the !DAO! datum is a letter or a digit');
  switch (dao.precision) {
    case 'none':
      return '!${datum.toUpperCase()}  !';
    case 'thousandths':
      if (!applied) return '!${datum.toUpperCase()}00!';
      return '!${datum.toUpperCase()}${numberString(latExtra)}${numberString(lonExtra)}!';
    case 'base91':
      if (!applied) return '!${datum.toLowerCase()}!!!';
      return '!${datum.toLowerCase()}${fromCharCode(latExtra + 33)}${fromCharCode(lonExtra + 33)}!';
  }
  return 'undefined';
}

// ---- weather

String _weatherValue(num? v, int width, num min, num max, String what) {
  if (v == null) return ''.padLeft(width, '.');
  final n = whole(v, min, max, what);
  if (n < 0) return '-${pad(-n, width - 1)}';
  return pad(n, width);
}

/// Snowfall in its three characters (vectors rulings, F3): rounded to hundredths if that leaves it
/// under 1, else to tenths if that leaves it under 10, else to a whole number; then a whole number
/// is three digits (`002`, 0.995 as `001`), one under 1 is `.` and two digits (`.50`), any other a
/// digit, `.` and a digit (`2.5`). One that rounds past 999 is refused.
String snowfallText(num inches) {
  if (!inches.isFinite) flag('not-a-number', 'snowfall is not a number of inches');
  final inchesValue = inches.toDouble();
  final hundredths = nearest(inchesValue * 100);
  if (hundredths < 0) flag('value-out-of-range', 'snowfall is negative');
  if (hundredths < 100) {
    return jsRemainder(hundredths, 100) == 0 ? '000' : '.${pad(hundredths, 2)}';
  }
  final tenths = nearest(inchesValue * 10);
  if (tenths < 100) {
    return jsRemainder(tenths, 10) == 0
        ? pad(tenths / 10, 3)
        : '${numberString(jsFloor(tenths / 10))}.${numberString(jsRemainder(tenths, 10))}';
  }
  return pad(whole(inchesValue, 0, 999, 'snowfall'), 3);
}

/// Weather fields after the wind: gust, temperature, rain, humidity, pressure, and on.
String weatherFields(Weather w, bool mandatory) {
  final out = StringBuffer();
  final gust = w.windGustMph;
  if (mandatory || gust != null) out.write('g${_weatherValue(gust, 3, 0, 999, 'gust')}');
  final temp = w.temperatureF;
  if (mandatory || temp != null) out.write('t${_weatherValue(temp, 3, -99, 999, 'temperature')}');
  final rain1h = w.rain1hIn;
  if (rain1h != null) out.write('r${_weatherValue(rain1h.toDouble() * 100, 3, 0, 999, 'rain in the last hour')}');
  final rain24h = w.rain24hIn;
  if (rain24h != null) out.write('p${_weatherValue(rain24h.toDouble() * 100, 3, 0, 999, 'rain in the last 24 hours')}');
  final rainMidnight = w.rainMidnightIn;
  if (rainMidnight != null) {
    out.write('P${_weatherValue(rainMidnight.toDouble() * 100, 3, 0, 999, 'rain since midnight')}');
  }
  final humidity = w.humidityPercent;
  if (humidity != null) {
    final h = whole(humidity, 1, 100, 'humidity', 'value-out-of-range', 0);
    out.write('h${h == 100 ? '00' : pad(h, 2)}');
  }
  final pressure = w.pressureMbar;
  if (pressure != null) out.write('b${_weatherValue(pressure.toDouble() * 10, 5, 0, 99999, 'pressure')}');
  final luminosity = w.luminosityWM2;
  if (luminosity != null) {
    final l = whole(luminosity, 0, 1999, 'luminosity');
    out.write(l < 1000 ? 'L${pad(l, 3)}' : 'l${pad(l - 1000, 3)}');
  }
  final snow = w.snow24hIn;
  if (snow != null) out.write('s${snowfallText(snow)}');
  final rainRaw = w.rainRaw;
  if (rainRaw != null) out.write('#${pad(whole(rainRaw, 0, 999, 'raw rain counter'), 3)}');
  final extra = w.extra;
  if (extra != null) {
    for (final e in extra) {
      // Extra fields are free text: a control character is refused as one, and text that would read
      // as something else (a field already read, a letter or a value of the wrong shape) as text that reads as a field.
      final letter = e.letter;
      final value = e.value;
      if (_controlRe.hasMatch('$letter$value')) {
        flag('invalid-character', 'an extra weather field contains a control character');
      }
      if (!_singleLetterRe.hasMatch(letter) || 'csgtrpPhbLl'.contains(letter)) {
        flag(
          'text-reads-as-field',
          '${jsonEncode(letter)} is not a letter an extra weather field can use (one letter the spec does not define)',
        );
      }
      if (!_extraValueRe.hasMatch(value) || !_endsDigitRe.hasMatch(value)) {
        flag(
          'text-reads-as-field',
          'the extra weather field value ${jsonEncode(value.length > 20 ? '${value.substring(0, 20)}...' : value)} is not digits, dots or -, ending in a digit',
        );
      } else if (value.length < 2) {
        flag(
          'text-reads-as-field',
          'the extra weather field value ${jsonEncode(value)} is one character, and a letter with one digit reads as text: use at least two',
        );
      }
      out.write(letter);
      out.write(value);
    }
  }
  final software = w.software;
  final unit = w.unit;
  if (software != null || unit != null) {
    // One thing, a letter then a 2-4 character unit: either alone is a field the report needs.
    if (software == null) {
      flag('missing-field', 'a weather unit goes with a software type');
    } else if (unit == null) {
      flag('missing-field', 'a weather software type goes with a unit');
    }
    if (_controlRe.hasMatch('${software ?? ''}${unit ?? ''}')) {
      flag('invalid-character', 'a weather software type or unit contains a control character');
    }
    if (software != null && !_singleLetterRe.hasMatch(software)) {
      flag('text-reads-as-field', 'the weather software type is one letter');
    }
    if (unit != null && (!_weatherUnitRe.hasMatch(unit) || RegExp(r'^[0-9]+$').hasMatch(unit))) {
      flag('text-reads-as-field', 'the weather unit is 2-4 letters, digits, - or _');
    }
    out.write(software ?? '');
    out.write(unit ?? '');
  }
  return out.toString();
}

final RegExp _singleLetterRe = RegExp(r'^[A-Za-z]$');
final RegExp _extraValueRe = RegExp(r'^[0-9.-]*$');
final RegExp _endsDigitRe = RegExp(r'[0-9]$');
final RegExp _weatherUnitRe = RegExp(r'^[A-Za-z0-9_-]{2,4}$');

final RegExp _controlRe = RegExp(r'[\x00-\x1f\x7f]');

/// A positionless weather report (`_`).
String encodeWeatherReport(WeatherReport d) {
  final timestamp = d.timestamp;
  if (timestamp == null) {
    flag('missing-field', 'a positionless weather report has a month/day/hour/minute timestamp');
  } else if (timestamp.kind != 'mdhm') {
    flag('invalid-timestamp', 'a positionless weather report has a month/day/hour/minute timestamp');
  } else if (!isValidTimestamp(timestamp)) {
    flag('invalid-timestamp', 'the timestamp is out of range');
  }
  final comment = d.comment;
  if (comment != null && comment.isNotEmpty) flag('field-not-allowed', 'a weather report has no comment');
  final t = timestamp?.kind == 'mdhm' ? timestamp! : AprsTimestamp('mdhm');
  final w = d.weather;
  final wind =
      'c${_weatherValue(w.windDirectionDegrees, 3, 0, 360, 'wind direction')}s${_weatherValue(w.windSpeedMph, 3, 0, 999, 'wind speed')}';
  return '_${pad(t.month, 2)}${pad(t.day, 2)}${pad(t.hour, 2)}${pad(t.minute, 2)}$wind${weatherFields(w, true)}';
}

// ---- the positioned body

/// The comment mode for how a comment is joined on.
typedef CommentMode = String;

/// Everything after the DTI (and timestamp / name): position, extension, comment...
class Body {
  /// Everything after the DTI (and timestamp / name): position, extension, comment...
  final String text;

  /// The compression type written, if any (the round-trip check expects it back).
  final CompressionType? compression;
  const Body(this.text, {this.compression});
}

List<String> _hasExtension(PositionedFields f) {
  final found = <String>[];
  if (f.phg != null) found.add('PHG');
  if (f.rangeMiles != null) found.add('range');
  if (f.dfs != null) found.add('DFS');
  if (f.area != null) found.add('area');
  return found;
}

class _ExtensionTexts {
  String? phg;
  String? rng;
  String? dfs;
  String? area;
}

/// Writes every data extension given, so each gets its own checks even when it conflicts with
/// another: a field whose place exists but is wanted twice keeps its own checks (vectors
/// interpretations.md, which refusal a record with two faults gets).
_ExtensionTexts _extensionTexts({Phg? phg, num? rangeMiles, Dfs? dfs, AreaObject? area}) {
  final out = _ExtensionTexts();
  if (phg != null) {
    var text =
        'PHG${numberString(exact(phg.power, 0, 9, 'power code'))}${_heightChar(phg.height)}'
        '${numberString(exact(phg.gain, 0, 9, 'gain code'))}'
        '${numberString(exact(phg.directivity, 0, 9, 'directivity code'))}';
    final bph = phg.beaconsPerHour;
    if (bph != null) text += '${_rateChar(bph)}/';
    out.phg = text;
  }
  if (rangeMiles != null) {
    out.rng = 'RNG${pad(whole(rangeMiles, 0, 9999, 'range'), 4)}';
  }
  if (dfs != null) {
    out.dfs =
        'DFS${numberString(exact(dfs.strength, 0, 9, 'strength'))}'
        '${_heightChar(dfs.height)}'
        '${numberString(exact(dfs.gain, 0, 9, 'gain code'))}'
        '${numberString(exact(dfs.directivity, 0, 9, 'directivity code'))}';
  }
  if (area != null) {
    final shape = AREA_SHAPES.indexOf(area.shape);
    final color = AREA_COLORS.indexOf(area.color);
    if (shape < 0 || color < 0) flag('invalid-code', 'unknown area shape or colour');
    final c = color < 10 ? '/${numberString(color)}' : numberString(color);
    out.area =
        '${numberString(shape)}'
        '${pad(exact(area.latOffset, 0, 99, 'area offset'), 2)}'
        '$c'
        '${pad(exact(area.lonOffset, 0, 99, 'area offset'), 2)}';
  }
  return out;
}

/// The course and speed with any DF bearing or storm data that extends it, uncompressed.
String courseText(PositionedFields f) {
  // DF or storm data with no course and speed follows `.../...`, which reads back as unknown
  // (vectors rulings, F8).
  var out = courseSpeed(f.courseDegrees, f.speedKnots);
  final dfBearing = f.dfBearing;
  if (dfBearing != null) {
    out +=
        '/${pad(exact(dfBearing.bearingDegrees, 0, 360, 'bearing'), 3)}'
        '/${numberString(exact(dfBearing.number, 0, 9, 'N'))}'
        '${numberString(exact(dfBearing.range, 0, 9, 'R'))}'
        '${numberString(exact(dfBearing.quality, 0, 9, 'Q'))}';
  }
  final storm = f.storm;
  if (storm != null) out += stormText(storm);
  return out;
}

/// Encodes a position and what follows it.
Body positionedBody(PositionedFields f, CommentMode mode) {
  final isWeather = f.symbol.code == '_';
  if (f.weather != null && !isWeather) {
    flag('symbol-mismatch', 'weather data needs the weather station symbol (_)');
  }
  if (isWeather && f.weather == null) {
    flag('symbol-mismatch', 'the weather station symbol (_) needs weather data');
  }
  // Weather data is a weather report whatever the symbol, so its rules apply too.
  final weather = f.weather;
  if (weather != null) return weatherBody(f);
  final exts = _hasExtension(f);
  // DF and storm data extend a course/speed, so they count as that extension (vectors rulings, F7).
  final hasCourse =
      f.courseDegrees != null || f.speedKnots != null || (!f.compressed && (f.dfBearing != null || f.storm != null));
  // A compressed report's course/speed and range live in the cs bytes, not the 7-byte extension.
  if (f.compressed) {
    if (hasCourse && f.rangeMiles != null) {
      flag('extension-conflict', 'course/speed and a range both want the cs bytes');
    }
  } else if (exts.length + (hasCourse ? 1 : 0) > 1) {
    final names = <String>[if (hasCourse) 'course/speed', ...exts];
    flag('extension-conflict', 'only one data extension can follow the symbol (${names.join(', ')})');
  }
  if (!f.compressed && f.dfBearing != null && f.storm != null) {
    flag('extension-conflict', 'DF and storm data both extend the course/speed');
  }
  if (!f.compressed && f.courseDegrees != null && f.area == null && f.symbol.table == '\\' && f.symbol.code == 'l') {
    flag('symbol-mismatch', 'course/speed on the area symbol (\\l) would read back as an area');
  }
  if (f.dfBearing != null && !(f.symbol.table == '/' && f.symbol.code == '\\')) {
    flag('symbol-mismatch', 'a DF bearing needs the DF symbol (/\\)');
  }
  if (f.storm != null && !(f.symbol.code == '@' && RegExp(r'^[/\\0-9A-Z]$').hasMatch(f.symbol.table))) {
    flag('symbol-mismatch', 'storm data needs a hurricane symbol (/@, \\@ or an overlaid @)');
  }
  if (f.signpost != null && !(f.symbol.table == '\\' && f.symbol.code == 'm')) {
    flag('symbol-mismatch', 'a signpost needs the signpost symbol (\\m)');
  }
  if (f.area != null && !(f.symbol.table == '\\' && f.symbol.code == 'l')) {
    flag('symbol-mismatch', 'an area object needs the area symbol (\\l)');
  }

  var out = '';
  CompressionType? compression;
  var altitudeInCs = false;
  num latExtra = 0;
  num lonExtra = 0;
  var daoApplied = false;
  if (f.compressed) {
    if (f.phg != null || f.dfs != null || f.area != null || f.dfBearing != null || f.storm != null) {
      flag('field-not-allowed', 'a compressed report carries only course/speed, range or altitude');
    }
    String? cs;
    compression = f.compression;
    if (hasCourse) {
      // The cs bytes hold both, so one alone would add a value the data does not have; a course of
      // 0 (after rounding) would read back as 360 (vectors rulings, F1, F5).
      if (f.courseDegrees == null) flag('missing-field', 'a compressed course/speed needs a course');
      if (f.speedKnots == null) flag('missing-field', 'a compressed course/speed needs a speed');
      final rangeMiles = f.rangeMiles;
      if (rangeMiles != null) compressedRange(rangeMiles);
      final courseDegrees = f.courseDegrees ?? 0;
      final speedKnots = f.speedKnots ?? 0;
      if (compression?.source == 'gga') {
        flag('extension-conflict', 'a GGA compression type means the cs bytes hold altitude');
      }
      final givenCourse = f.courseDegrees;
      if (givenCourse != null) {
        whole(courseDegrees, 1, 360, 'course', 'value-out-of-range', 0);
      }
      cs = compressedDirection(courseDegrees) + compressedSpeed(speedKnots, 'speed');
      compression = compression ?? DEFAULT_COMPRESSION;
    } else if (f.rangeMiles != null) {
      if (compression?.source == 'gga') {
        flag('extension-conflict', 'a GGA compression type means the cs bytes hold altitude');
      }
      cs = compressedRange(f.rangeMiles!);
      compression = compression ?? DEFAULT_COMPRESSION;
    } else if (f.altitudeFeet != null && compression?.source == 'gga') {
      final alt = _ggaAltitude(f.altitudeFeet!);
      cs = alt.cs;
      altitudeInCs = alt.exact;
    } else if (compression != null) {
      flag('missing-field', 'a compression type needs cs data (course/speed, range or altitude)');
    }
    final pos = _compressedPosition(f, cs, compression);
    out += pos.text;
    latExtra = pos.latExtra;
    lonExtra = pos.lonExtra;
    daoApplied = true;
  } else {
    if (f.compression != null) flag('field-not-allowed', 'an uncompressed position has no compression type');
    final pos = _uncompressedPosition(f);
    out += pos.text;
    latExtra = pos.latExtra;
    lonExtra = pos.lonExtra;
    daoApplied = (f.ambiguity ?? 0) == 0;
    final course = hasCourse ? courseText(f) : null;
    final e = _extensionTexts(phg: f.phg, rangeMiles: f.rangeMiles, dfs: f.dfs, area: f.area);
    out += course ?? e.phg ?? e.rng ?? e.dfs ?? e.area ?? '';
  }
  // After the data extension: the frequency with its fields, first, where radios read it (APRS12c
  // ch. 18); the signpost or corridor braces; the altitude, unless the compressed cs bytes carry it
  // exactly; the free text; base-91 telemetry; the !DAO! (vectors rulings, E3).
  var text = '';
  // A frequency straight after a 7-byte extension follows a / (a PHGR already ends in one); after a
  // compressed position, or a position with no extension, it follows straight on.
  final extended = !f.compressed && (hasCourse || exts.isNotEmpty);
  final frequency = f.frequency;
  if (frequency != null) {
    text += (extended && !out.endsWith('/') ? '/' : '') + frequencyText(frequency);
  }
  var braces = '';
  final signpost = f.signpost;
  if (signpost != null) {
    // Printable ASCII, a space included, other than the braces around it.
    if (!RegExp(r'^[\x20-\x7a\x7c\x7e]{1,3}$').hasMatch(signpost)) {
      flag('invalid-character', 'a signpost is 1-3 printable ASCII characters other than { and }');
    }
    braces = '{$signpost}';
  }
  final area = f.area;
  final corridorWidth = area?.corridorWidthMiles;
  if (area != null && corridorWidth != null) {
    if (area.shape != 'line-down-right' && area.shape != 'line-down-left') {
      flag('field-not-allowed', 'only a line has a corridor');
    }
    braces = '{${numberString(exact(corridorWidth, 0, 999, 'corridor width'))}}';
  }
  text += braces;
  // With a GGA compression type the altitude belongs in the cs bytes; a course or range that wants
  // them too is an extension conflict.
  final csWanted = compression?.source == 'gga' && (hasCourse || f.rangeMiles != null);
  // The altitude is wanted twice there, so it keeps its own checks: the nearest cs value, and the
  // /A= that wins when the cs bytes do not hold it exactly.
  final altitudeFeet = f.altitudeFeet;
  if (altitudeFeet != null && !altitudeInCs) {
    if (!csWanted) {
      text += altitudeText(altitudeFeet);
    } else if (!_ggaAltitude(altitudeFeet).exact) {
      text += altitudeText(altitudeFeet);
    }
  }
  final comment = f.comment ?? '';
  if (comment.isNotEmpty || mode == 'delimited') {
    // After a frequency (and anything after it) the free text follows a space, unless that would
    // make it read as one of the frequency's fields.
    if ((f.frequency != null && mode != 'joined') || mode == 'spaced') text += ' ';
    text += (mode == 'delimited' ? '/' : '') + freeText(comment, 'the comment');
  }
  final telemetry = f.telemetry;
  if (telemetry != null) text += telemetryText(telemetry);
  if (f.dao != null) text += daoText(f, latExtra, lonExtra, daoApplied);
  return Body(out + text, compression: compression);
}

String stormText(Storm s) {
  final type = s.type == 'tropical-storm'
      ? 'TS'
      : s.type == 'hurricane'
      ? 'HC'
      : s.type == 'tropical-depression'
      ? 'TD'
      : refuse('invalid-code', 'unknown storm type');
  // Each field is digits: one with no value has no form (vectors README, storm data).
  String v(num? n, int width, String what) {
    if (n == null) return refuse('missing-field', 'storm data needs its $what');
    return pad(exact(n, 0, math.pow(10, width) - 1, what), width);
  }

  var out =
      '/$type/${v(s.sustainedWindKnots, 3, 'sustained wind')}'
      '^${v(s.gustKnots, 3, 'gust')}'
      '/${v(s.centralPressureMbar, 4, 'pressure')}'
      '>${v(s.hurricaneRadiusNm, 3, 'radius')}'
      '&${v(s.tropicalStormRadiusNm, 3, 'radius')}';
  if (s.wholeGaleRadiusNm != null) out += '%${v(s.wholeGaleRadiusNm, 3, 'radius')}';
  return out;
}

Body weatherBody(PositionedFields f) {
  final w = f.weather!;
  final comment = f.comment;
  if (comment != null && comment.isNotEmpty) flag('field-not-allowed', 'a weather report has no comment');
  // The wind holds the data extension (uncompressed) or the cs bytes (compressed).
  if (f.frequency != null || f.signpost != null) {
    flag('field-not-allowed', 'a weather report carries only weather data');
  }
  if (f.phg != null || f.dfs != null || f.area != null || f.dfBearing != null || f.storm != null) {
    flag(f.compressed ? 'field-not-allowed' : 'extension-conflict', 'a weather report carries only weather data');
  }
  if (f.rangeMiles != null && !f.compressed) {
    flag('extension-conflict', 'a weather report carries only weather data');
  }
  if (f.courseDegrees != null || f.speedKnots != null) {
    flag('extension-conflict', 'a weather report has wind, not course and speed');
  }
  if (f.telemetry != null) {
    flag('field-not-allowed', 'comment telemetry goes in a comment, which a weather report does not have');
  }
  var out = '';
  CompressionType? compression;
  num latExtra = 0;
  num lonExtra = 0;
  var daoApplied = false;
  var altitudeInCs = false;
  if (f.compressed) {
    compression = f.compression;
    String? cs;
    // A course and speed want the cs bytes that hold the wind or a GGA altitude: they conflict,
    // and keep their own checks in the cs form.
    final courseDegrees = f.courseDegrees;
    if (courseDegrees != null) whole(courseDegrees, 1, 360, 'course', 'value-out-of-range', 0);
    final speedKnots = f.speedKnots;
    if (speedKnots != null) compressedSpeed(speedKnots, 'speed');
    final altitudeFeet = f.altitudeFeet;
    if (altitudeFeet != null && compression?.source == 'gga') _ggaAltitude(altitudeFeet);
    final windDirection = w.windDirectionDegrees;
    final windSpeed = w.windSpeedMph;
    if (windDirection != null || windSpeed != null) {
      if (windDirection == null || windSpeed == null) {
        flag('missing-field', 'compressed wind needs both direction and speed');
      }
      final dir = windDirection ?? 0;
      if (windDirection != null) whole(dir, 0, 360, 'wind direction');
      cs = compressedDirection(dir) + compressedSpeed((windSpeed ?? 0) / KNOTS_TO_MPH, 'wind speed');
      compression = compression ?? DEFAULT_COMPRESSION;
      if (compression.source == 'gga') {
        flag('extension-conflict', 'a GGA compression type means the cs bytes hold altitude');
      }
      final rangeMiles = f.rangeMiles;
      if (rangeMiles != null) {
        compressedRange(rangeMiles);
        flag('extension-conflict', 'the cs bytes hold the wind, so they cannot hold a range');
      }
    } else if (altitudeFeet != null && compression?.source == 'gga') {
      // With no comment to hold a /A=, the nearest value the cs bytes hold (vectors rulings, F14).
      cs = _ggaAltitude(altitudeFeet).cs;
      altitudeInCs = true;
      final rangeMiles = f.rangeMiles;
      if (rangeMiles != null) {
        compressedRange(rangeMiles);
        flag('extension-conflict', 'the cs bytes hold the altitude, so they cannot hold a range');
      }
    } else if (f.rangeMiles != null) {
      if (compression?.source == 'gga') {
        flag('extension-conflict', 'a GGA compression type means the cs bytes hold altitude');
      }
      cs = compressedRange(f.rangeMiles!);
      compression = compression ?? DEFAULT_COMPRESSION;
    } else if (compression != null) {
      flag('missing-field', 'a compression type needs cs data');
    }
    final pos = _compressedPosition(f, cs, compression);
    out += pos.text;
    latExtra = pos.latExtra;
    lonExtra = pos.lonExtra;
    daoApplied = true;
    if (f.altitudeFeet != null && !altitudeInCs) {
      flag('field-not-allowed', 'a weather report has no altitude in its comment');
    }
    out += weatherFields(w, true);
  } else {
    if (f.compression != null) flag('field-not-allowed', 'an uncompressed position has no compression type');
    if (f.altitudeFeet != null) flag('field-not-allowed', 'a weather report has no altitude in its comment');
    // The wind holds the data extension: what else wants it conflicts, and keeps its own checks.
    if (f.courseDegrees != null || f.speedKnots != null || f.dfBearing != null || f.storm != null) {
      courseText(f);
    }
    _extensionTexts(phg: f.phg, rangeMiles: f.rangeMiles, dfs: f.dfs, area: f.area);
    final pos = _uncompressedPosition(f);
    out += pos.text;
    latExtra = pos.latExtra;
    lonExtra = pos.lonExtra;
    daoApplied = (f.ambiguity ?? 0) == 0;
    out += courseSpeed(w.windDirectionDegrees, w.windSpeedMph, 'wind direction');
    out += weatherFields(w, true);
  }
  // Comment telemetry has no place in a weather report (field-not-allowed, flagged above), so its own
  // checks do not run.
  if (f.dao != null) out += daoText(f, latExtra, lonExtra, daoApplied);
  return Body(out, compression: compression);
}

// ---- the reports

Body encodePositionReport(PositionReport d, CommentMode mode) {
  String dti;
  var ts = '';
  final timestamp = d.timestamp;
  if (timestamp != null) {
    ts = timestamp7(timestamp);
    dti = d.messaging ? '@' : '/';
  } else {
    dti = d.messaging ? '=' : '!';
  }
  final body = positionedBody(d, mode);
  return Body('$dti$ts${body.text}', compression: body.compression);
}

Body encodeObject(ObjectReport d, CommentMode mode) {
  // Data built by hand, not checked by the type system, may have no name at all: an empty name.
  final name = d.name;
  if (!RegExp(r'^[\x20-\x7e]{1,9}$').hasMatch(name)) {
    flag('invalid-name', 'an object name is 1-9 printable ASCII characters');
  }
  if (name.endsWith(' ')) flag('padding-space', 'an object name cannot end in a space, which reads as padding');
  final timestamp = d.timestamp;
  if (timestamp == null) flag('missing-field', 'an object report always has a timestamp');
  final ts = timestamp != null ? timestamp7(timestamp) : '';
  final body = positionedBody(d, mode);
  return Body(';${name.padRight(9, ' ')}${d.killed ? '_' : '*'}$ts${body.text}', compression: body.compression);
}

Body encodeItem(ItemReport d, CommentMode mode) {
  // Data built by hand, not checked by the type system, may have no name at all: an empty name.
  final name = d.name;
  if (!RegExp(r'^[\x20-\x7e]{3,9}$').hasMatch(name)) {
    flag('invalid-name', 'an item name is 3-9 printable ASCII characters');
  }
  if (RegExp(r'[!_]').hasMatch(name)) flag('invalid-name', 'an item name cannot contain ! or _');
  final body = positionedBody(d, mode);
  return Body(')$name${d.killed ? '_' : '!'}${body.text}', compression: body.compression);
}

// ---- Mic-E (APRS12c ch. 10)

const Map<String, int> _standard = {
  'off-duty': 7,
  'en-route': 6,
  'in-service': 5,
  'returning': 4,
  'committed': 3,
  'special': 2,
  'priority': 1,
  'emergency': 0,
};
const Map<String, int> _custom = {
  'custom0': 7,
  'custom1': 6,
  'custom2': 5,
  'custom3': 4,
  'custom4': 3,
  'custom5': 2,
  'custom6': 1,
};

String _micEDestination(MicEReport d, _Digits lat, num lonDegrees) {
  final message = d.micEMessage;
  var bits = 0;
  var custom = false;
  if (_standard.containsKey(message)) {
    bits = _standard[message]!;
  } else if (_custom.containsKey(message)) {
    bits = _custom[message]!;
    custom = true;
  } else {
    flag('invalid-code', 'the Mic-E message $message has no encoding');
  }
  final given = d.ambiguity ?? 0;
  final ambiguity = isWholeNumber(given) && given >= 0 && given <= 4 ? given.toInt() : 0;
  final digits = pad(lat.degrees, 2) + pad(lat.hundredths, 4);
  var out = '';
  for (var k = 0; k < 6; k++) {
    final blanked = k >= 6 - ambiguity;
    final digit = jsCharCodeAt(digits, k) - 48;
    bool isFlag;
    if (k < 3) {
      isFlag = ((bits >> (2 - k)) & 1) == 1;
    } else if (k == 3) {
      isFlag = !isNegative(d.latitude);
    } else if (k == 4) {
      isFlag = lonDegrees <= 9 || lonDegrees >= 100;
    } else {
      isFlag = isNegative(d.longitude);
    }
    if (k < 3 && isFlag && custom) {
      out += blanked ? 'K' : fromCharCode(65 + digit);
    } else if (isFlag) {
      out += blanked ? 'Z' : fromCharCode(80 + digit);
    } else {
      out += blanked ? 'L' : fromCharCode(48 + digit);
    }
  }
  final destinationSsid = d.destinationSsid;
  if (destinationSsid != null && destinationSsid != 0) {
    out += '-${numberString(exact(destinationSsid, 0, 15, 'destination SSID'))}';
  }
  return out;
}

/// The most and least metres the Mic-E altitude bytes hold: 91^3 - 1 less 10,000 m below sea level.
const int micEAltitudeMinM = -10000;
const int micEAltitudeMaxM = 91 * 91 * 91 - 1 - 10000;

/// Whether `v` is within 1e-6 of a whole number.
bool _nearlyWhole(num v) {
  if (!v.isFinite) return false;
  return (v - v.round()).abs() <= 1e-6;
}

/// Where neutral Mic-E data puts its altitude (vectors README, Encoding): in a `/A=` only when only
/// a `/A=` holds it exactly, that is a whole number of feet within six digits that the Mic-E bytes
/// do not hold exactly (not a whole number of metres, or outside their range); otherwise in the
/// Mic-E altitude bytes, rounded to the metre.
bool micEAltitudeInText(num feet) {
  if (!_nearlyWhole(feet)) return false;
  final f = feet.round();
  if (f < -99999 || f > 999999) return false;
  final m = feet * METRES_PER_FOOT;
  final exactInBytes = _nearlyWhole(m) && m.round() >= micEAltitudeMinM && m.round() <= micEAltitudeMaxM;
  return !exactInBytes;
}

/// Whether a `/A=` holds an altitude exactly: a whole number of feet within six digits.
bool micEAltitudeInAltitude(num feet) {
  return feet.isFinite && _nearlyWhole(feet) && feet.round() >= -99999 && feet.round() <= 999999;
}

/// The form of a Mic-E altitude written first: the `/A=` it came from, or one only a `/A=` holds
/// exactly; otherwise the Mic-E bytes. A builder asks for the bytes first (`bytesFirst`, passed to
/// the encoder and kept on no object).
String micEAltitudeForm(MicEReport d, bool bytesFirst) {
  if (d.altitudeInComment) return 'text';
  final feet = d.altitudeFeet;
  return !bytesFirst && feet != null && feet.isFinite && micEAltitudeInText(feet) ? 'text' : 'bytes';
}

/// Whether a `/A=` is the next form for this Mic-E data: its altitude is written in the bytes first and a `/A=` holds it exactly.
bool micEAltitudeHasNextForm(MicEReport d, bool bytesFirst) {
  final feet = d.altitudeFeet;
  return feet != null &&
      !d.altitudeInComment &&
      micEAltitudeForm(d, bytesFirst) == 'bytes' &&
      micEAltitudeInAltitude(feet);
}

/// The Mic-E altitude bytes for an altitude in feet, rounded once to the metre; one outside their range is refused.
String micEAltitudeBytes(num feet) {
  final metres = nearest(feet * METRES_PER_FOOT);
  if (metres < micEAltitudeMinM || metres > micEAltitudeMaxM) {
    flag('value-out-of-range', 'a Mic-E altitude is $micEAltitudeMinM to $micEAltitudeMaxM metres');
    return '';
  }
  return '${base91(metres + 10000, 3)}}';
}

class MicEEncoded {
  final String text;
  final String destination;
  const MicEEncoded(this.text, this.destination);
}

/// A Mic-E report: the information field and the destination address.
MicEEncoded encodeMicE(MicEReport d, CommentMode mode, [String? altitudeForm, bool bytesFirst = false]) {
  if (d.compressed || d.compression != null) flag('field-not-allowed', 'a Mic-E report is not compressed');
  if (!(d.latitude >= -90 && d.latitude <= 90)) {
    flag(numberFault(d.latitude), 'latitude ${numberString(d.latitude)} is out of range');
  }
  if (!(d.longitude >= -180 && d.longitude <= 180)) {
    flag(numberFault(d.longitude), 'longitude ${numberString(d.longitude)} is out of range');
  }
  checkSymbol(d.symbol);
  if (d.weather != null) flag('field-not-allowed', 'a Mic-E report has no weather data');
  if (d.dfBearing != null || d.storm != null || d.area != null || d.signpost != null) {
    flag('field-not-allowed', 'a Mic-E report cannot carry that data');
  }
  final given = d.ambiguity ?? 0;
  // A level outside 0-4 is refused; the position is written with none so the rest can be checked.
  final ambiguity = isWholeNumber(given) && given >= 0 && given <= 4 ? given.toInt() : 0;
  if (ambiguity != given) flag(numberFault(given), 'ambiguity is 0-4 digits');
  final digitsMode = _digitsMode(d);
  final lat = _digitsOf(d.latitude, digitsMode, ambiguity);
  final lon = _digitsOf(d.longitude, digitsMode, ambiguity);
  if (lat.degrees > 90 || (lat.degrees == 90 && lat.hundredths > 0)) {
    flag('value-out-of-range', 'latitude is out of range');
  }
  if (lon.degrees > 179) flag('value-has-no-form', 'Mic-E longitude is below 180 degrees');
  if (ambiguity > 0 && lat.degrees == 90) {
    flag('value-has-no-form', 'an ambiguous position at the pole has no form');
  }
  final destination = _micEDestination(d, lat, lon.degrees);
  // Longitude
  final deg = lon.degrees;
  num dByte;
  if (deg <= 9) {
    dByte = deg + 90 + 28;
  } else if (deg <= 99) {
    dByte = deg + 28;
  } else if (deg <= 109) {
    dByte = deg + 8;
  } else {
    dByte = deg - 100 + 28;
  }
  // With ambiguity the digits a decoder ignores are written as the centre it reports (vectors
  // README, Mic-E): 03.5x is 03.55, 03.xx 03.50, 0x.xx 05.00, xx.xx 30.00.
  var lonHundredths = lon.hundredths;
  if (ambiguity == 1) {
    lonHundredths = jsFloor(lonHundredths / 10) * 10 + 5;
  } else if (ambiguity == 2) {
    lonHundredths = jsFloor(lonHundredths / 100) * 100 + 50;
  } else if (ambiguity == 3) {
    lonHundredths = jsFloor(lonHundredths / 1000) * 1000 + 500;
  } else if (ambiguity == 4) {
    lonHundredths = 3000;
  }
  final mValue = jsFloor(lonHundredths / 100);
  final hundredths = jsRemainder(lonHundredths, 100);
  final mByte = mValue < 10 ? mValue + 88 : mValue + 28;
  final hByte = hundredths + 28;
  // Speed and course in their printable forms (APRS12c ch. 10): speed tens + 80 below 190 knots,
  // and as they are from 190 on (190-199 is /, not DEL: vectors rulings, E5); course + 400.
  final speed = d.speedKnots == null ? 0 : whole(d.speedKnots!, 0, 799, 'speed');
  // A course of 0 (after rounding) reads back as no course, so it is refused (vectors rulings, F1).
  final course = d.courseDegrees == null ? 0 : whole(d.courseDegrees!, 1, 360, 'course', 'value-out-of-range', 0);
  final tens = jsFloor(speed / 10);
  final spByte = tens < 19 ? tens + 80 + 28 : tens + 28;
  final dcByte = jsRemainder(speed, 10) * 10 + jsFloor(course / 100) + 4 + 28;
  final seByte = jsRemainder(course, 100) + 28;
  final dti = d.oldData ? "'" : '`';
  var info =
      dti +
      fromCharCode(dByte) +
      fromCharCode(mByte) +
      fromCharCode(hByte) +
      fromCharCode(spByte) +
      fromCharCode(dcByte) +
      fromCharCode(seByte) +
      d.symbol.code +
      d.symbol.table;

  final legacyTelemetry = d.legacyTelemetry;
  if (legacyTelemetry != null && legacyTelemetry.isNotEmpty) {
    // A 255 would be taken for Kenwood 0xFF padding and removed on the way back in.
    if (legacyTelemetry.length != 5) {
      flag('malformed', 'obsolete Mic-E binary telemetry is 5 values, each 0-254');
    } else if (legacyTelemetry.any((v) => !v.isFinite || v != v.truncate() || v < 0 || v > 255)) {
      flag('value-out-of-range', 'obsolete Mic-E binary telemetry is 5 values, each 0-254');
    } else if (legacyTelemetry.any((v) => v == 255)) {
      flag('value-has-no-form', 'obsolete Mic-E binary telemetry is 5 values, each 0-254');
    }
    info += fromCharCode(0x1d) + legacyTelemetry.map(fromCharCode).join();
  }

  // Status text: type code, altitude, locator, then the comment elements, then the suffix.
  var text = '';
  final typeCode = d.typeCode;
  if (typeCode != null) {
    if (!"`'>] ".contains(typeCode) || typeCode.length != 1) {
      flag('invalid-code', "the Mic-E type code is `, ', >, ] or a space");
    }
    text += typeCode;
  }
  num? altitudeInComment;
  final altitudeFeet = d.altitudeFeet;
  if (altitudeFeet != null) {
    if (!altitudeFeet.isFinite) flag('not-a-number', 'altitude is not a number');
    // A builder asks for the Mic-E bytes first; decoded data written back keeps the `/A=` it came from.
    final form = altitudeForm ?? micEAltitudeForm(d, bytesFirst);
    if (form == 'text') {
      if (!d.altitudeInComment && !micEAltitudeInAltitude(altitudeFeet)) {
        flag('value-has-no-form', 'a /A= does not hold this Mic-E altitude exactly');
      }
      altitudeInComment = altitudeFeet;
    } else if (altitudeFeet.isFinite) {
      final alt = micEAltitudeBytes(altitudeFeet);
      // With no type code the first altitude byte would be read as one: the Mic-E bytes have no
      // clean form, so a `/A=` takes the altitude when it holds it exactly, else it has no form.
      if (alt.isNotEmpty && typeCode == null && text.isEmpty && "`'>] ".contains(alt[0])) {
        if (micEAltitudeInAltitude(altitudeFeet)) {
          altitudeInComment = altitudeFeet;
        } else {
          flag('value-has-no-form', 'a Mic-E altitude whose first byte is a type code character has no form');
        }
      } else {
        text += alt;
      }
    }
  }
  var after = '';
  final exts = [
    d.phg != null ? 1 : 0,
    d.rangeMiles != null ? 1 : 0,
    d.dfs != null ? 1 : 0,
  ].fold<int>(0, (a, b) => a + b);
  if (exts > 1) flag('extension-conflict', 'only one data extension can follow');
  // Mic-E has no place for an area, so its checks do not run here.
  final e = _extensionTexts(phg: d.phg, rangeMiles: d.rangeMiles, dfs: d.dfs);
  after += e.phg ?? e.rng ?? e.dfs ?? '';
  if (altitudeInComment != null) after += altitudeText(altitudeInComment);
  var rest = '';
  final frequency = d.frequency;
  if (frequency != null) {
    rest += (exts > 0 && altitudeInComment == null && !after.endsWith('/') ? '/' : '') + frequencyText(frequency);
  }
  final comment = d.comment ?? '';
  if (comment.isNotEmpty || mode == 'delimited') {
    if ((rest.isNotEmpty && mode != 'joined') || mode == 'spaced') rest += ' ';
    rest += (mode == 'delimited' ? '/' : '') + freeText(comment, 'the comment');
  }
  after += rest;
  // Telemetry and the !DAO! are lifted before a locator is read, so they follow it straight on
  // (vectors rulings, F16).
  var lifted = '';
  final telemetry = d.telemetry;
  if (telemetry != null) lifted += telemetryText(telemetry);
  if (d.dao != null) lifted += daoText(d, lat.extra, lon.extra, ambiguity == 0);
  final locator = d.locator;
  if (locator != null) {
    if (!RegExp(r'^[A-R]{2}[0-9]{2}(?:[A-X]{2})?$').hasMatch(locator)) {
      flag('malformed', 'the locator is 4 or 6 characters, upper case');
    }
    text += '$locator/G';
    if (after.isNotEmpty) text += ' ';
  }
  text += after + lifted;
  final deviceSuffix = d.deviceSuffix;
  if (deviceSuffix != null) {
    if (typeCode == null) {
      flag('missing-field', 'a Mic-E device suffix needs a type code');
    } else if (identifyMicE(typeCode, deviceSuffix) == null) {
      flag('invalid-code', 'the Mic-E device suffix is not one the device database knows for the type code');
    }
    text += deviceSuffix;
  }
  // A comment that starts with 0x1D is refused as text with a control character, by freeText.
  info += text;
  if (info.isNotEmpty) {
    final last = info.codeUnitAt(info.length - 1);
    if (last == 0x0d || last == 0x0a) {
      flag('invalid-character', 'a Mic-E information field cannot end in a line break');
    }
  }
  return MicEEncoded(info, destination);
}
