// Differential dump, in the three modes of aprs-vectors' README ("Comparing implementations"),
// read by its tools/compare.py. Every file is gzip-compressed JSON lines, in the input's order.
//
//   dart run bin/aprs_dump.dart lines.hex.gz dart.jsonl.gz               decode (the default)
//   dart run bin/aprs_dump.dart --encode data.jsonl.gz dart-encode.jsonl.gz
//   dart run bin/aprs_dump.dart --build recipes.jsonl.gz dart-build.jsonl.gz

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aprs/aprs.dart';

import 'package:aprs/src/bytes.dart' show encodeUtf8, hexToBytes;
import 'package:aprs/src/neutral.dart' show fromNeutralData, toNeutralData, toNeutralHeader;
import 'package:aprs/src/recipe.dart' show buildRecipe;

/// JSON that may hold the non-standard tokens NaN, Infinity and -Infinity, which generate.py
/// writes with --nonfinite: they are read as numbers, outside strings only.
dynamic parseJson(String line) {
  if (!line.contains('NaN') && !line.contains('Infinity')) return jsonDecode(line);
  const mark = '\u0000nonfinite:';
  final out = StringBuffer();
  var inString = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (inString) {
      out.write(c);
      if (c == '\\') {
        i++;
        if (i < line.length) out.write(line[i]);
      } else if (c == '"') {
        inString = false;
      }
      continue;
    }
    if (c == '"') {
      inString = true;
      out.write(c);
      continue;
    }
    String? token;
    if (line.startsWith('-Infinity', i)) {
      token = '-Infinity';
    } else if (line.startsWith('Infinity', i)) {
      token = 'Infinity';
    } else if (line.startsWith('NaN', i)) {
      token = 'NaN';
    }
    if (token != null) {
      out.write(jsonEncode('$mark$token'));
      i += token.length - 1;
      continue;
    }
    out.write(c);
  }
  Object? reviveValue(Object? v) {
    if (v is String && v.startsWith(mark)) {
      switch (v.substring(mark.length)) {
        case 'NaN':
          return double.nan;
        case 'Infinity':
          return double.infinity;
        case '-Infinity':
          return double.negativeInfinity;
      }
    }
    return v;
  }

  final root = jsonDecode(out.toString());
  final stack = <Object>[root as Object];
  while (stack.isNotEmpty) {
    final v = stack.removeLast();
    if (v is List) {
      for (var i = 0; i < v.length; i++) {
        final x = v[i];
        if (x is String) {
          v[i] = reviveValue(x);
        } else if (x is List || x is Map) {
          stack.add(x as Object);
        }
      }
    } else if (v is Map) {
      for (final k in v.keys.toList()) {
        final x = v[k];
        if (x is String) {
          v[k] = reviveValue(x);
        } else if (x is List || x is Map) {
          stack.add(x as Object);
        }
      }
    }
  }
  return root;
}

String _lowerHex(Uint8List bytes) {
  final out = StringBuffer();
  for (final b in bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

Uint8List _concat(Uint8List a, Uint8List b) {
  final out = Uint8List(a.length + b.length);
  out.setAll(0, a);
  out.setAll(a.length, b);
  return out;
}

bool _sameNumber(num a, num b) {
  if (a is int && b is int) return a == b;
  final scale = a.abs() > b.abs() ? a.abs() : b.abs();
  return (a - b).abs() <= 1e-9 * (scale >= 1 ? scale : 1);
}

bool _same(Object? a, Object? b) {
  if (a is num && b is num) return _sameNumber(a, b);
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_same(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

Map<String, dynamic> decodedAgain(Uint8List line, bool withHeader) {
  try {
    final packet = decodeTnc2(line, ParseOptions.lenient);
    final out = <String, dynamic>{};
    if (withHeader) out['header'] = toNeutralHeader(packet);
    out['data'] = toNeutralData(packet.data);
    out['diagnostics'] = packet.diagnostics.map(formatDiagnostic).toList();
    return out;
  } on AprsHeaderError catch (e) {
    return {'header_error': e.diagnostics.map(formatDiagnostic).toList()};
  }
}

// ---- decode

class _Decoded {
  final AprsPacket? packet;
  final Map<String, dynamic> json;
  _Decoded(this.packet, this.json);
}

_Decoded _result(Uint8List bytes, ParseOptions options) {
  try {
    final packet = decodeTnc2(bytes, options);
    return _Decoded(packet, {
      'header': toNeutralHeader(packet),
      'data': toNeutralData(packet.data),
      'diagnostics': packet.diagnostics.map(formatDiagnostic).toList(),
    });
  } on AprsHeaderError catch (e) {
    return _Decoded(null, {'header_error': e.diagnostics.map(formatDiagnostic).toList()});
  }
}

Uint8List _sentInfo(AprsPacket packet) {
  var end = packet.information.length;
  while (end > 0 && (packet.information[end - 1] == 0x0d || packet.information[end - 1] == 0x0a)) {
    end--;
  }
  return packet.information.sublist(0, end);
}

({String how, Uint8List? info, String? destination, String? refusal}) _reencode(_Decoded lenient) {
  final packet = lenient.packet;
  if (packet == null || packet.data is Unrecognized) return (how: 'none', info: null, destination: null, refusal: null);
  EncodedInformation encoded;
  try {
    encoded = encodeInformation(packet.data);
  } on AprsEncodeError catch (e) {
    return (how: 'refused', info: null, destination: null, refusal: e.code);
  }
  final destination = encoded.destination ?? packet.destination;
  var how = 'fails';
  if (_equalBytes(encoded.information, _sentInfo(packet)) &&
      (packet.data is! MicEReport || destination == packet.destination)) {
    how = 'identical';
  } else {
    final line = _concat(encodeUtf8('${packet.source}>${encoded.destination ?? 'APZ001'}:'), encoded.information);
    try {
      final again = decodeTnc2(line, ParseOptions.lenient);
      if (!again.diagnostics.any((d) => d.severity != 'info') &&
          _same(toNeutralData(again.data), lenient.json['data'])) {
        how = 'equivalent';
      }
    } on AprsHeaderError {
      how = 'fails';
    }
  }
  return (
    how: how,
    info: encoded.information,
    destination: packet.data is MicEReport ? encoded.destination : null,
    refusal: null,
  );
}

bool _equalBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

AprsSymbol? _symbolOfData(AprsData data) {
  if (data is PositionedData) return data.symbol;
  if (data is StatusReport) return data.symbol;
  return null;
}

Phg? _phgOfData(AprsData data) {
  if (data is PositionedData) return data.phg;
  return null;
}

Map<String, dynamic> apiView(AprsPacket packet) {
  final api = <String, dynamic>{
    'source': packet.source,
    'destination': packet.destination,
    'third_party': packet.thirdParty,
    'path': [for (final e in packet.path) e.used ? '${e.address}*' : e.address],
  };
  final q = packet.qConstruct;
  if (q != null) {
    final qo = <String, dynamic>{'construct': q.construct};
    if (q.station != null) qo['station'] = q.station;
    api['q_construct'] = qo;
  } else {
    api['q_construct'] = null;
  }
  api['has_errors'] = hasErrors(packet);
  api['has_warnings'] = hasWarnings(packet);
  try {
    api['tnc2'] = _lowerHex(packetToTnc2Bytes(packet));
  } on AprsEncodeError catch (e) {
    api['tnc2'] = 'refused';
    api['tnc2_refusal'] = e.code;
  }
  try {
    api['ax25'] = _lowerHex(packetToAx25(packet));
  } on AprsEncodeError catch (e) {
    api['ax25'] = 'refused';
    api['ax25_refusal'] = e.code;
  }
  final d = packet.device;
  if (d != null) {
    final device = <String, dynamic>{};
    if (d.vendor != null) device['vendor'] = d.vendor;
    if (d.model != null) device['model'] = d.model;
    if (d.className != null) device['class'] = d.className;
    api['device'] = device;
  } else {
    api['device'] = null;
  }
  final symbol = _symbolOfData(packet.data);
  if (symbol != null) {
    final desc = describeSymbol(symbol);
    if (desc != null) api['symbol'] = {'description': desc};
  }
  final phg = _phgOfData(packet.data);
  if (phg != null && packet.data is PositionedData) {
    final v = phgValues(phg);
    api['phg'] = {
      'watts': v.powerWatts,
      'height_feet': v.heightFeet,
      'gain_db': v.gainDb,
      'directivity_degrees': v.directivityDegrees,
    };
  }
  if (packet.data is ThirdParty) {
    api['inner'] = apiView((packet.data as ThirdParty).packet);
  }
  return api;
}

Map<String, dynamic> decodeRecord(int n, String line) {
  final bytes = hexToBytes(line.trim());
  final lenient = _result(bytes, ParseOptions.lenient);
  final strict = _result(bytes, ParseOptions.strict);
  final re = _reencode(lenient);
  final record = <String, dynamic>{'n': n, 'lenient': lenient.json, 'strict': strict.json, 'reencode': re.how};
  if (re.refusal != null) record['reencode_refusal'] = re.refusal;
  if (re.info != null) {
    record['written'] = _lowerHex(re.info!);
    if (re.destination != null) record['written_destination'] = re.destination;
  }
  if (lenient.packet != null) record['api'] = apiView(lenient.packet!);
  return record;
}

// ---- encode

/// Drops an empty string value, a null or false object value, an empty path, a zero destination
/// SSID, as the data form leaves them out.
void _dropEmptyStrings(Object? root) {
  final stack = <Object?>[root];
  while (stack.isNotEmpty) {
    final x = stack.removeLast();
    if (x is List) {
      for (final v in x) {
        if (v is Map || v is List) stack.add(v);
      }
    } else if (x is Map) {
      final keys = x.keys.toList();
      for (final k in keys) {
        final v = x[k];
        final ks = k.toString();
        if (v == null ||
            v == false ||
            (ks == 'destination_ssid' && v == 0) ||
            (v == '' && ks != 'reply_ack' && !((ks == 'source' || ks == 'destination') && x.containsKey('data')))) {
          x.remove(k);
        } else if (v is Map || v is List) {
          stack.add(v);
        }
      }
    }
  }
}

/// Keys `a` holds that `b` does not, as paths. Walked with an explicit stack, so deeply nested
/// data does not overflow the call stack.
List<String> _lostKeys(Object? a, Object? b, [List<String>? out]) {
  final result = out ?? <String>[];
  final stack = <(Object?, Object?, String)>[(a, b, '')];
  while (stack.isNotEmpty) {
    final (x, y, path) = stack.removeLast();
    if (x is List) {
      if (y is List) {
        for (var i = x.length - 1; i >= 0; i--) {
          stack.add((x[i], i < y.length ? y[i] : null, '$path[$i]'));
        }
      }
    } else if (x is Map) {
      final keys = x.keys.toList();
      for (var j = keys.length - 1; j >= 0; j--) {
        final k = keys[j];
        final ks = k.toString();
        if (ks == 'message_id' && (x['type'] == 'ack' || x['type'] == 'reject')) continue;
        if (ks == 'analog' && x['type'] == 'telemetry' && x[ks] is List && (x[ks] as List).isEmpty) continue;
        if (ks == 'capabilities' && x['type'] == 'capabilities' && x[ks] is List && (x[ks] as List).isEmpty) continue;
        if (ks == 'path' && x[ks] is List && (x[ks] as List).isEmpty && x.containsKey('data')) continue;
        final p = path.isEmpty ? ks : '$path.$ks';
        if (y is! Map || !y.containsKey(ks)) {
          result.add(p);
        } else {
          stack.add((x[ks], y[ks], p));
        }
      }
    }
  }
  return result;
}

Map<String, dynamic> encodeRecord(int index, String line) {
  final parsed = parseJson(line) as Map;
  final n = parsed['n'] ?? index;
  final data = parsed['data'];
  _dropEmptyStrings(data);
  AprsData own;
  try {
    own = fromNeutralData((data as Map).cast<String, dynamic>());
  } on RangeError catch (e) {
    return {'n': n, 'result': 'unsupported', 'reason': e.message};
  }
  final lost = _lostKeys(data, toNeutralData(own));
  if (lost.isNotEmpty) {
    return {'n': n, 'result': 'unsupported', 'reason': 'aprs-dart data has no ${lost.join(', ')}'};
  }
  EncodedInformation encoded;
  try {
    encoded = encodeInformation(own);
  } on AprsEncodeError catch (e) {
    return {'n': n, 'result': 'refused', 'reason': e.message, 'refusal': e.code};
  }
  final destination = encoded.destination ?? 'APZ001';
  final again = decodedAgain(_concat(encodeUtf8('N0CALL>$destination:'), encoded.information), false);
  return {
    'n': n,
    'result': 'written',
    'info': _lowerHex(encoded.information),
    'destination': destination,
    'again': again,
  };
}

// ---- build

Map<String, dynamic> _frameOf(BuiltPacket packet) {
  try {
    return {'ax25': _lowerHex(packet.toAx25())};
  } on AprsEncodeError catch (e) {
    return {'ax25': 'refused', 'ax25_refusal': e.code};
  }
}

Map<String, dynamic> buildRecord(int index, String line) {
  final recipe = (parseJson(line) as Map).cast<String, dynamic>();
  final n = recipe['n'] ?? index;
  final r = buildRecipe(n is int ? n : index, recipe, 'tnc2');
  final out = <String, dynamic>{
    'n': n,
    if (r.result != 'built') 'result': r.result,
    if (r.reason != null) 'reason': r.reason,
    if (r.refusal != null) 'refusal': r.refusal,
    if (r.viaTool) 'via': 'tool',
  };
  Map<String, dynamic> frame;
  if (r.packet != null) {
    frame = _frameOf(r.packet!);
  } else if (r.result == 'refused') {
    frame = {'ax25': 'refused', 'ax25_refusal': r.refusal};
  } else {
    frame = {};
  }
  if (r.result != 'built') {
    out.addAll(frame);
    return out;
  }
  return {'n': n, 'result': 'built', 'tnc2': _lowerHex(r.bytes!), 'again': decodedAgain(r.bytes!, true), ...frame};
}

Future<void> main(List<String> args) async {
  String mode = 'decode';
  var rest = [...args];
  if (rest.isNotEmpty && (rest[0] == '--encode' || rest[0] == '-encode')) {
    mode = 'encode';
    rest = rest.sublist(1);
  } else if (rest.isNotEmpty && (rest[0] == '--build' || rest[0] == '-build')) {
    mode = 'build';
    rest = rest.sublist(1);
  }
  if (rest.length != 2) {
    stderr.writeln('usage: dart run bin/aprs_dump.dart [--encode|--build] <in.gz> <out.jsonl.gz>');
    exit(2);
  }
  final inputPath = rest[0];
  final outputPath = rest[1];

  final outFile = File(outputPath).openWrite();
  final gzipOut = ZLibEncoder(gzip: true, level: 1).startChunkedConversion(_ByteSink(outFile));
  final lineSink = utf8.encoder.startChunkedConversion(gzipOut);

  final input = File(
    inputPath,
  ).openRead().transform(ZLibDecoder(gzip: true)).transform(utf8.decoder).transform(const LineSplitter());
  var n = 0;
  await for (final line in input) {
    if (line.isEmpty) continue;
    late Map<String, dynamic> record;
    if (mode == 'decode') {
      record = decodeRecord(n, line);
    } else if (mode == 'encode') {
      record = encodeRecord(n, line);
    } else {
      record = buildRecord(n, line);
    }
    lineSink.add('${jsonEncode(record)}\n');
    n++;
  }
  lineSink.close();
  await outFile.flush();
  await outFile.close();
  stdout.writeln('$outputPath: $n $mode records');
}

class _ByteSink implements Sink<List<int>> {
  final IOSink out;
  _ByteSink(this.out);

  @override
  void add(List<int> data) => out.add(data);

  @override
  void close() {}
}
