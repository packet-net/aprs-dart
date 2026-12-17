// Helpers for running the conformance vectors (vectors/README.md, "Checking a case").

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aprs/aprs.dart';

import 'package:aprs/src/bytes.dart' show encodeUtf8, hexToBytes;
import 'package:aprs/src/neutral.dart' show toNeutralData, toNeutralHeader;

/// The vectors: the submodule, or another checkout given by APRS_VECTORS.
String vectorsDir() {
  final env = Platform.environment['APRS_VECTORS'];
  if (env != null && env.isNotEmpty) return env.endsWith('/') ? env : '$env/';
  return '${Directory.current.path}/vectors/';
}

class CaseFile {
  final String file;
  final List<Map<String, dynamic>> cases;
  CaseFile(this.file, this.cases);
}

List<CaseFile> loadCases() {
  final dir = '${vectorsDir()}cases/';
  final files = Directory(dir)
      .listSync()
      .whereType<File>()
      .map((f) => f.path.split('/').last)
      .where((f) => f.endsWith('.json'))
      .toList()
    ..sort();
  return [
    for (final file in files)
      CaseFile(
        file,
        ((jsonDecode(File('$dir$file').readAsStringSync()) as Map)['cases'] as List)
            .map((e) => (e as Map).cast<String, dynamic>())
            .toList(),
      ),
  ];
}

Set<String> loadTolerable() {
  final codes = (jsonDecode(File('${vectorsDir()}codes.json').readAsStringSync()) as Map)['codes'] as List;
  return {
    for (final c in codes)
      if ((c as Map)['tolerable'] == true) c['id'] as String,
  };
}

class DecodeInput {
  final String kind; // tnc2 or ax25
  final Uint8List bytes;
  DecodeInput(this.kind, this.bytes);
}

Uint8List _concat(Uint8List a, Uint8List b) {
  final out = Uint8List(a.length + b.length);
  out.setAll(0, a);
  out.setAll(a.length, b);
  return out;
}

DecodeInput decodeInput(Map<String, dynamic> input) {
  if (input['tnc2'] != null) return DecodeInput('tnc2', encodeUtf8(input['tnc2'] as String));
  if (input['tnc2_hex'] != null) return DecodeInput('tnc2', hexToBytes(input['tnc2_hex'] as String));
  if (input['ax25_hex'] != null) return DecodeInput('ax25', hexToBytes(input['ax25_hex'] as String));
  final info = input['info'] != null ? encodeUtf8(input['info'] as String) : hexToBytes(input['info_hex'] as String);
  final source = input['source']?.toString() ?? 'N0CALL';
  final destination = input['destination']?.toString() ?? 'APZ001';
  final pathList = input['path'] as List?;
  final path = pathList != null && pathList.isNotEmpty ? ',${pathList.join(',')}' : '';
  return DecodeInput('tnc2', _concat(encodeUtf8('$source>$destination$path:'), info));
}

class Result {
  final List<String>? headerError;
  final Map<String, dynamic>? header;
  final Map<String, dynamic>? data;
  final List<String> diagnostics;
  final AprsPacket? packet;

  Result({this.headerError, this.header, this.data, this.diagnostics = const [], this.packet});
}

Result decode(DecodeInput input, ParseOptions options) {
  try {
    final packet = input.kind == 'tnc2' ? decodeTnc2(input.bytes, options) : decodeAx25(input.bytes, options);
    return Result(
      header: toNeutralHeader(packet),
      data: toNeutralData(packet.data),
      diagnostics: packet.diagnostics.map(formatDiagnostic).toList(),
      packet: packet,
    );
  } on AprsHeaderError catch (e) {
    return Result(headerError: e.diagnostics.map(formatDiagnostic).toList());
  }
}

/// Numbers agree within 1e-9, relative to the larger magnitude (absolute below 1).
bool numberEqual(num a, num b) {
  if (a is int && b is int) return a == b;
  final scale = a.abs() > b.abs() ? a.abs() : b.abs();
  return (a - b).abs() <= 1e-9 * (scale >= 1 ? scale : 1);
}

/// Where two neutral values differ, as paths; empty when they agree.
List<String> differences(Object? a, Object? b, [String path = '', List<String>? out]) {
  final result = out ?? <String>[];
  if (a is num && b is num) {
    if (!numberEqual(a, b)) result.add('$path: $a vs $b');
  } else if (a is List && b is List) {
    if (a.length != b.length) {
      result.add('$path: length ${a.length} vs ${b.length}');
    } else {
      for (var i = 0; i < a.length; i++) {
        differences(a[i], b[i], '$path[$i]', result);
      }
    }
  } else if (a is Map && b is Map) {
    final keys = <String>{...a.keys.map((e) => e.toString()), ...b.keys.map((e) => e.toString())};
    for (final k in keys) {
      if (!a.containsKey(k)) {
        result.add('$path.$k: missing (expected ${jsonEncode(b[k])})');
      } else if (!b.containsKey(k)) {
        result.add('$path.$k: unexpected ${jsonEncode(a[k])}');
      } else {
        differences(a[k], b[k], '$path.$k', result);
      }
    }
  } else if (a != b) {
    result.add('$path: ${jsonEncode(a)} vs ${jsonEncode(b)}');
  }
  return result;
}

/// Multiset difference of diagnostics.
List<String> diagnosticDifferences(List<String> actual, List<String> expected) {
  final count = <String, int>{};
  for (final d in actual) {
    count[d] = (count[d] ?? 0) + 1;
  }
  for (final d in expected) {
    count[d] = (count[d] ?? 0) - 1;
  }
  final out = <String>[];
  for (final e in count.entries) {
    final n = e.value;
    if (n > 0) out.add('extra ${e.key}${n > 1 ? ' x$n' : ''}');
    if (n < 0) out.add('missing ${e.key}${n < -1 ? ' x${-n}' : ''}');
  }
  return out;
}

/// Compares a result with an expectation `{data, diagnostics, header?, header_error?}`.
List<String> compareResult(Result actual, Map<String, dynamic> expected) {
  if (expected['header_error'] != null) {
    final err = actual.headerError;
    if (err == null) {
      return ['expected a header error ${jsonEncode(expected['header_error'])}, got data ${jsonEncode(actual.data)}'];
    }
    return diagnosticDifferences(err, (expected['header_error'] as List).cast<String>())
        .map((d) => 'header_error $d')
        .toList();
  }
  if (actual.headerError != null) {
    return ['unexpected header error ${jsonEncode(actual.headerError)}'];
  }
  final out = <String>[];
  differences(actual.data, expected['data'], 'data', out);
  final expectedDiags = ((expected['diagnostics'] as List?) ?? const []).cast<String>();
  out.addAll(diagnosticDifferences(actual.diagnostics, expectedDiags).map((d) => 'diagnostics $d'));
  if (expected['header'] != null) differences(actual.header, expected['header'], 'header', out);
  return out;
}

/// The single tolerable code a case's lenient decoding used, if exactly one.
String? singleTolerance(Map<String, dynamic> c, Set<String> tolerable) {
  final used = <String>{};
  final diags = ((c['expect'] as Map)['diagnostics'] as List?) ?? const [];
  for (final d in diags.cast<String>()) {
    final parts = d.split(':');
    if (parts[0] == 'warning' && tolerable.contains(parts[1])) used.add(parts[1]);
  }
  return used.length == 1 ? used.first : null;
}

class StrictExpectation {
  final String kind; // same, full, rejected
  final Map<String, dynamic>? expect;
  final String? code;
  final bool header;
  StrictExpectation(this.kind, {this.expect, this.code, this.header = false});
}

StrictExpectation strictExpectation(Map<String, dynamic> c) {
  final strict = c['strict'] ?? 'same';
  if (strict == 'same') return StrictExpectation('same', expect: (c['expect'] as Map).cast<String, dynamic>());
  final sm = (strict as Map).cast<String, dynamic>();
  if (sm['rejected_by'] != null) {
    return StrictExpectation('rejected', code: sm['rejected_by'] as String, header: sm['header'] == true);
  }
  return StrictExpectation(
    'full',
    expect: {
      'data': sm['data'],
      'diagnostics': sm['diagnostics'] ?? const [],
    },
  );
}

/// Checks a result against the strict expectation.
List<String> checkStrict(Result actual, Map<String, dynamic> c) {
  final exp = strictExpectation(c);
  if (exp.kind != 'rejected') return compareResult(actual, exp.expect!);
  final error = 'error:${exp.code}';
  if (exp.header) {
    if (actual.headerError == null) {
      return [
        'expected the header rejected by ${exp.code}, got ${jsonEncode(actual.data)} ${jsonEncode(actual.diagnostics)}'
      ];
    }
    return actual.headerError!.contains(error) ? [] : ['header error lacks $error: ${jsonEncode(actual.headerError)}'];
  }
  if (actual.headerError != null) {
    return ['expected rejection by ${exp.code}, got a header error ${jsonEncode(actual.headerError)}'];
  }
  final out = <String>[];
  differences(actual.data, {'type': 'unrecognized', 'reason': 'malformed'}, 'data', out);
  if (!actual.diagnostics.contains(error)) {
    out.add('diagnostics lack $error: ${jsonEncode(actual.diagnostics)}');
  }
  return out;
}
