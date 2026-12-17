// Shared pieces of the encoder.

import 'dart:convert';

import '../bytes.dart';
import '../errors.dart';
import '../types.dart';

export '../errors.dart' show AprsEncodeError, ShapeFault;

/// The tocall used when none is given: the experimental `APZ` range.
const String DEFAULT_DESTINATION = 'APZ001';

/// Thrown when the encoder declines to write something the spec does not allow; says why.
///
/// [AprsEncodeError] and [ShapeFault] live in ../errors.dart.

/// Marks an object whose refusal code can be read by [firstRefusal].
abstract class Coded {
  String get code;
}

/// Throws when the encoder declines to write something the spec does not allow; says why.
Never refuse(String code, String reason) {
  throw AprsEncodeError(reason, code);
}

/// The order in which several faults in one packet are reported: the first code that applies wins
/// (vectors README, Refusal reasons). A header given that no form can be (an address that is not
/// one, a path no line or frame reads back) comes first, a field wrong on its own is wrong whatever
/// else is given, then what the report has no place for, then the companions, the read-back safety
/// nets, the size, and last what the form written cannot carry (a call or a line break).
const List<String> refusalOrder = [
  'not-encodable',
  'invalid-address',
  'invalid-path',
  'invalid-third-party-header',
  'invalid-addressee',
  'invalid-name',
  'invalid-timestamp',
  'not-a-number',
  'value-out-of-range',
  'value-has-no-form',
  'invalid-code',
  'invalid-symbol',
  'invalid-character',
  'too-long',
  'padding-space',
  'malformed',
  'invalid-message-id',
  'invalid-nmea',
  'extension-conflict',
  'field-not-allowed',
  'symbol-mismatch',
  'missing-field',
  'value-given-twice',
  'text-reads-as-field',
  'does-not-read-back',
  'information-field-too-long',
  'ax25-cannot-carry',
  'tnc2-cannot-carry',
];

/// Where a code sits in the reporting order; a code outside it comes last.
int refusalRank(String code) {
  final i = refusalOrder.indexOf(code);
  return i < 0 ? refusalOrder.length : i;
}

String _codeOf(Object? e) {
  if (e is AprsEncodeError) return e.code;
  if (e is ShapeFault) return e.code;
  if (e is Coded) return e.code;
  final dynamic d = e;
  return d.code as String;
}

/// The refusal that comes first in the reporting order (the earliest among equals).
T firstRefusal<T>(List<T> all) {
  var best = all.first;
  var bestRank = refusalRank(_codeOf(best));
  for (var i = 1; i < all.length; i++) {
    final e = all[i];
    final rank = refusalRank(_codeOf(e));
    if (rank < bestRank) {
      best = e;
      bestRank = rank;
    }
  }
  return best;
}

/// The code for a value that fails a range check: not-a-number for NaN or an infinity, else out of range.
String numberFault(num value) {
  return value.isFinite ? 'value-out-of-range' : 'not-a-number';
}

/// Marks data a builder was given a value for in two units; the encoder refuses it with the rest of its faults.
T markGivenTwice<T extends Object>(T data, String reason) {
  if (data is AprsData) {
    data.givenTwiceReason = reason;
  } else if (data is Weather) {
    data.givenTwiceReason = reason;
  }
  return data;
}

/// Why data was marked as given in two units, if it was.
String? givenTwiceReason(Object? data) {
  if (data is AprsData) return data.givenTwiceReason;
  if (data is Weather) return data.givenTwiceReason;
  return null;
}

/// Marks message data a builder was given an empty message ID for: a builder's empty ID is refused, where neutral data's is no ID.
T markEmptyMessageId<T extends AprsData>(T data) {
  data.emptyMessageId = true;
  return data;
}

/// Whether message data was marked as given an empty message ID by a builder.
bool hasEmptyMessageId(AprsData data) => data.emptyMessageId;

/// The shape faults held for data until the rest of it has been checked.
List<ShapeFault> pendingShapeFaults(AprsData data) => data.shapeFaults;

/// The fields the neutral form gave that this type has no place for.
List<String> strayFields(AprsData data) => data.strayFields.toList();

class _Fault {
  final String code;
  final String message;
  const _Fault(this.code, this.message);
}

List<_Fault>? _faults;
List<_Fault>? _lateFaults;

/// Notes a fault found only by reading the written field back under its header (inner Mic-E data whose
/// inner destination is not the one it computes): reported only when no rule check found a fault, so
/// every other refusal comes first whatever its place in the order.
void flagLate(String code, String reason) {
  if (_lateFaults == null) throw AprsEncodeError(reason, code);
  _lateFaults!.add(_Fault(code, reason));
}

/// Notes a fault and carries on, so that every fault in the data is found and the one that comes
/// first in the reporting order is the one reported. Outside `collect` it refuses at once. A fault
/// noted is a plain record: an error (with the stack it captures) is made only for the one reported,
/// so data with thousands of faults costs no more than data with one.
void flag(String code, String reason) {
  if (_faults == null) throw AprsEncodeError(reason, code);
  _faults!.add(_Fault(code, reason));
}

/// Runs an encoder step, and refuses with the first-ranked of the faults it flagged or threw. A
/// step that goes wrong on the way past a flagged fault (data it cannot use) is not reported.
T collect<T>(T Function() step) {
  final outer = _faults;
  final outerLate = _lateFaults;
  final mine = <_Fault>[];
  final late = <_Fault>[];
  _faults = mine;
  _lateFaults = late;
  late T result;
  Object? other;
  StackTrace? otherStack;
  var failed = false;
  try {
    result = step();
  } on AprsEncodeError catch (e) {
    mine.add(_Fault(e.code, e.message));
  } catch (e, st) {
    failed = true;
    other = e;
    otherStack = st;
  } finally {
    _faults = outer;
    _lateFaults = outerLate;
  }
  if (mine.isEmpty && late.isNotEmpty && !failed) mine.add(late.first);
  if (mine.isNotEmpty) {
    final first = firstRefusal(mine);
    throw AprsEncodeError(first.message, first.code);
  }
  if (failed) Error.throwWithStackTrace(other as Object, otherStack!);
  return result;
}

/// How near a half, in steps, a value is taken for the half.
const double _halfTolerance = 1e-6;

/// A number as JavaScript's `String(n)` gives it: whole doubles without a trailing `.0`.
String numberString(num v) {
  if (v is int) {
    if (v >= -9007199254740991 && v <= 9007199254740991) return v.toString();
    // JavaScript numbers are doubles: an integer beyond 2^53 is rounded as a double.
    var s = v.toDouble().toString();
    if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
    return s;
  }
  if (v.isNaN) return 'NaN';
  if (v.isInfinite) return v.isNegative ? '-Infinity' : 'Infinity';
  if (v == 0) return '0';
  var s = v.toString();
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return s;
}

/// Dart's `floor` with JavaScript's `Math.floor`: NaN and infinities pass through.
num jsFloor(num v) {
  if (!v.isFinite) return v;
  return v.floor();
}

/// JavaScript's `%` remainder: the sign follows the dividend.
num jsRemainder(num a, num b) {
  if (a.isNaN || b.isNaN) return double.nan;
  if (a.isInfinite) return double.nan;
  if (b.isInfinite) return a;
  if (b == 0) return double.nan;
  return a.remainder(b);
}

/// JavaScript's `String.fromCharCode`: truncates and takes the code modulo 65536;
/// NaN and infinities give code 0.
String fromCharCode(num code) {
  if (!code.isFinite) return String.fromCharCode(0);
  return String.fromCharCode(code.truncate() & 0xffff);
}

/// JavaScript's `charCodeAt`, returning NaN past the end.
num jsCharCodeAt(String s, int i) {
  if (i < 0 || i >= s.length) return double.nan;
  return s.codeUnitAt(i);
}

/// A whole number in the JavaScript `Number.isInteger` sense.
bool isWholeNumber(num v) => v.isFinite && v == v.truncateToDouble();

String pad(num n, int width) {
  return numberString(n).padLeft(width, '0');
}

/// The nearest whole number, halves away from zero, as the vectors' rules round wherever they say
/// "nearest" (`Math.round` takes a half towards +infinity, so -2.5 to -2). A value within 1e-6 of a
/// half is the half: decimal text such as 58.585 is seldom exactly that in binary, and the half the
/// text means wins (vectors rulings, F2).
num nearest(num value) {
  if (!value.isFinite) return value;
  // JavaScript numbers are doubles; using them here avoids 64-bit integer overflow, e.g. on abs()
  // of the smallest signed 64-bit integer.
  final d = value.toDouble();
  final abs = d.abs();
  final below = abs.floorToDouble();
  final n = abs - below >= 0.5 - _halfTolerance ? below + 1.0 : below;
  return d < 0 ? -n : n;
}

/// A whole number within [min, max], else refused; a fraction is rounded to the nearest.
num whole(num value, num min, num max, String what, [String outside = 'value-out-of-range', num? noForm]) {
  if (!value.isFinite) flag('not-a-number', '$what is not a number');
  final n = nearest(value);
  if (noForm != null && n == noForm) {
    flag(
      'value-has-no-form',
      '$what ${numberString(value)} is out of range (${numberString(min)}-${numberString(max)})',
    );
  } else if (n < min || n > max) {
    flag(outside, '$what ${numberString(value)} is out of range (${numberString(min)}-${numberString(max)})');
  }
  return n;
}

/// A whole number within [min, max], else refused, for a field the form holds only in whole units or
/// as a code (a PHG or DFS digit, an Agrelo quality, a comment telemetry sequence): a fraction there is
/// outside what the field holds, `value-out-of-range`, never rounded. Rounding is for the step fields
/// the Encoding rule lists, and `whole` does that.
num exact(num value, num min, num max, String what) {
  if (!value.isFinite) {
    flag('not-a-number', '$what is not a number');
  } else if (!isWholeNumber(value)) {
    flag('value-out-of-range', '$what ${numberString(value)} is not a whole number');
  } else if (value < min || value > max) {
    flag(
      'value-out-of-range',
      '$what ${numberString(value)} is out of range (${numberString(min)}-${numberString(max)})',
    );
  }
  return value;
}

final RegExp _controlRe = RegExp(r'[\x00-\x1f\x7f]');
final RegExp _lineBreakRe = RegExp(r'[\r\n]');

/// Free text as UTF-8 bytes (a binary string); refuses a control character (a byte below 0x20, a
/// line break included, or 0x7F). Text that is data, test data, is refused only a line break, which
/// receivers strip: `controls` false.
String freeText(String text, String what, [bool controls = true]) {
  if (controls ? _controlRe.hasMatch(text) : _lineBreakRe.hasMatch(text)) {
    flag('invalid-character', '$what contains a control character');
  }
  return encodeUtf8Binary(text);
}

bool isValidTimestamp(AprsTimestamp t) {
  bool ok(int v, int lo, int hi) => v >= lo && v <= hi;
  switch (t.kind) {
    case 'dhm-zulu':
    case 'dhm-local':
      return ok(t.day, 1, 31) && ok(t.hour, 0, 23) && ok(t.minute, 0, 59);
    case 'hms':
      return ok(t.hour, 0, 23) && ok(t.minute, 0, 59) && ok(t.second, 0, 59);
    case 'mdhm':
      return ok(t.month, 1, 12) && ok(t.day, 1, 31) && ok(t.hour, 0, 23) && ok(t.minute, 0, 59);
  }
  return false;
}

/// A 7-byte timestamp for a position or object report.
String timestamp7(AprsTimestamp t) {
  if (!isValidTimestamp(t)) flag('invalid-timestamp', 'the timestamp is out of range');
  switch (t.kind) {
    case 'dhm-zulu':
      return '${pad(t.day, 2)}${pad(t.hour, 2)}${pad(t.minute, 2)}z';
    case 'dhm-local':
      return '${pad(t.day, 2)}${pad(t.hour, 2)}${pad(t.minute, 2)}/';
    case 'hms':
      return '${pad(t.hour, 2)}${pad(t.minute, 2)}${pad(t.second, 2)}h';
    case 'mdhm':
      return refuse('invalid-timestamp', 'a month/day/hour/minute timestamp is only for positionless weather reports');
  }
  return '';
}

void checkSymbol(AprsSymbol symbol) {
  if (symbol.code.length != 1 || symbol.table.length != 1) {
    flag('invalid-symbol', 'a symbol is a table and a code, one character each');
  }
  final code = symbol.code.isEmpty ? double.nan : symbol.code.codeUnitAt(0);
  if (code < 0x21 || code > 0x7e) flag('invalid-symbol', 'the symbol code is not printable ASCII');
  final t = symbol.table;
  final ok =
      t == '/' ||
      t == '\\' ||
      (t.compareTo('0') >= 0 && t.compareTo('9') <= 0) ||
      (t.compareTo('A') >= 0 && t.compareTo('Z') <= 0);
  if (!ok) flag('invalid-symbol', 'the symbol table ${jsonEncode(t)} is not /, \\, 0-9 or A-Z');
}

String base91(num value, int width) {
  var v = value;
  var out = '';
  for (var i = 0; i < width; i++) {
    out = fromCharCode(jsRemainder(v, 91) + 33) + out;
    v = jsFloor(v / 91);
  }
  return out;
}

/// A number as plain decimal text: the shortest that reads back as the same number, with no
/// exponent and no `+`, a `0` before a leading point and no trailing `.0` (`0.53`, `-94`, 1e61 as
/// `1` and 61 zeros, 1e-7 as `0.0000001`; vectors rulings, F11).
String numberText(num v) {
  if (!v.isFinite) flag('not-a-number', 'a value is not a number');
  if (v == 0) return '0';
  final shortest = numberString(v);
  final m = RegExp(r'^(-?)([0-9])(?:\.([0-9]+))?e([+-][0-9]+)$').firstMatch(shortest);
  if (m == null) return shortest;
  final sign = m.group(1)!;
  final digits = m.group(2)! + (m.group(3) ?? '');
  // The point sits after the first digit; the exponent moves it.
  final point = 1 + int.parse(m.group(4)!);
  if (point <= 0) return '${sign}0.${''.padLeft(-point, '0')}$digits';
  if (point >= digits.length) return sign + digits + ''.padLeft(point - digits.length, '0');
  return '$sign${digits.substring(0, point)}.${digits.substring(point)}';
}
