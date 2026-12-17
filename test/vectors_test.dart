// Runs every case in the conformance vectors (the vectors submodule) with every check its README
// defines: one test per check per case, named after the case id and the check.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aprs/aprs.dart';
import 'package:test/test.dart';

import 'package:aprs/src/bytes.dart' show encodeUtf8, hexToBytes;
import 'package:aprs/src/neutral.dart' show fromNeutralData, toNeutralData;
import 'package:aprs/src/recipe.dart' show buildRecipe;
import 'harness.dart';

class _KnownDifference {
  final String id;
  final String check;
  final String reason;
  _KnownDifference(this.id, this.check, this.reason);
}

List<_KnownDifference> _loadKnown() {
  final f = File('${Directory.current.path}/test/known-differences.json');
  if (!f.existsSync()) return [];
  final m = jsonDecode(f.readAsStringSync()) as Map;
  return [
    for (final d in (m['differences'] as List? ?? const []))
      _KnownDifference((d as Map)['id'] as String, d['check'] as String, d['reason'] as String),
  ];
}

final _known = _loadKnown();
String? _knownReason(String id, String check) {
  for (final k in _known) {
    if (k.id == id && k.check == check) return k.reason;
  }
  return null;
}

final _tolerable = loadTolerable();
var _toleranceRan = 0;

void _check(String id, String name, void Function() body) {
  final reason = _knownReason(id, name);
  if (reason != null) {
    test('$id $name (known difference: $reason)', () {}, skip: reason);
  } else {
    test('$id $name', body);
  }
}

void _fail(List<String> problems) {
  expect(problems, isEmpty, reason: problems.join('\n'));
}

Uint8List _sentInfo(AprsPacket packet) {
  var end = packet.information.length;
  while (end > 0 && (packet.information[end - 1] == 0x0d || packet.information[end - 1] == 0x0a)) {
    end--;
  }
  return packet.information.sublist(0, end);
}

String _hex(Uint8List bytes) {
  final out = StringBuffer();
  for (final b in bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

String _latin1(Uint8List bytes) => String.fromCharCodes(bytes);

List<String> _canonicalCheck(Map<String, dynamic> c, Uint8List written, bool required) {
  Uint8List want;
  final ci = c['canonical_info'];
  if (ci is String) {
    want = encodeUtf8(ci);
  } else if (c['canonical_info_hex'] is String) {
    want = hexToBytes(c['canonical_info_hex'] as String);
  } else {
    return required ? ['the case gives no canonical_info'] : [];
  }
  return _hex(want) == _hex(written)
      ? []
      : ['wrote ${jsonEncode(_latin1(written))}, canonical ${jsonEncode(_latin1(want))}'];
}

List<String> _reencodeCheck(Map<String, dynamic> c, Result lenient) {
  if (lenient.headerError != null) return ['the lenient decoder rejected the header'];
  final packet = lenient.packet!;
  EncodedInformation encoded;
  try {
    encoded = encodeInformation(packet.data);
  } on AprsEncodeError catch (e) {
    if (c['reencode'] != 'refused') return ['the encoder refused: ${e.message}'];
    final want = c['reencode_refusal'] as String?;
    return want == null || want == e.code ? [] : ['refused with ${e.code} (${e.message}), want $want'];
  }
  if (c['reencode'] == 'refused') {
    return ['expected a refusal, wrote ${jsonEncode(_latin1(encoded.information))}'];
  }
  if (c['reencode'] == 'rounded') return _canonicalCheck(c, encoded.information, true);
  final destination = encoded.destination ?? packet.destination;
  if (c['reencode'] == 'identical') {
    final problems = <String>[];
    final want = _sentInfo(packet);
    if (_hex(want) != _hex(encoded.information)) {
      problems.add('wrote ${jsonEncode(_latin1(encoded.information))}, sent ${jsonEncode(_latin1(want))}');
    }
    if (packet.data is MicEReport && destination != packet.destination) {
      problems.add('destination $destination, sent ${packet.destination}');
    }
    return problems;
  }
  final header = encodeUtf8('${packet.source}>${encoded.destination ?? 'APZ001'}:');
  final line = Uint8List(header.length + encoded.information.length)
    ..setAll(0, header)
    ..setAll(header.length, encoded.information);
  final again = decodeTnc2(line, ParseOptions.lenient);
  final problems = differences(toNeutralData(again.data), lenient.data, 'data');
  final bad = again.diagnostics.map(formatDiagnostic).where((d) => !d.startsWith('info:')).toList();
  if (bad.isNotEmpty) problems.add('re-decoding reported ${bad.join(', ')}');
  if (problems.isNotEmpty) {
    problems.add('wrote ${jsonEncode(_latin1(encoded.information))}');
  } else {
    problems.addAll(_canonicalCheck(c, encoded.information, false));
  }
  return problems;
}

List<String> _encodeCheck(Map<String, dynamic> c) {
  final input = (c['input'] as Map)['encode'] as Map;
  final data = fromNeutralData(input.cast<String, dynamic>());
  EncodedInformation encoded;
  try {
    encoded = encodeInformation(data);
  } on AprsEncodeError catch (e) {
    final expect = c['expect'] as Map;
    if (expect['refused'] != true) return ['the encoder refused: ${e.message}'];
    final want = expect['refusal'] as String?;
    return want == null || want == e.code ? [] : ['refused with ${e.code} (${e.message}), want $want'];
  }
  final expect = c['expect'] as Map;
  if (expect['refused'] == true) {
    return ['expected a refusal, wrote ${jsonEncode(_latin1(encoded.information))}'];
  }
  final problems = <String>[];
  final want = encodeUtf8(expect['info'] as String);
  if (_hex(want) != _hex(encoded.information)) {
    problems.add('wrote ${jsonEncode(_latin1(encoded.information))}, want ${jsonEncode(_latin1(want))}');
  }
  if (expect['destination'] != null && encoded.destination != expect['destination']) {
    problems.add('destination ${encoded.destination}, want ${expect['destination']}');
  }
  return problems;
}

List<String> _buildCheck(Map<String, dynamic> c) {
  final input = c['input'] as Map;
  final r = buildRecipe(0, (input['build'] as Map).cast<String, dynamic>(), input['write'] == 'ax25' ? 'ax25' : 'tnc2');
  if (r.result == 'unsupported') return ['the recipe is unsupported: ${r.reason}'];
  final expect = c['expect'] as Map;
  if (r.result == 'refused') {
    if (expect['refused'] != true) return ['the builder refused (${r.refusal}): ${r.reason}'];
    final want = expect['refusal'] as String?;
    return want == null || want == r.refusal ? [] : ['refused with ${r.refusal} (${r.reason}), want $want'];
  }
  if (expect['refused'] == true) {
    return ['expected a refusal, built ${jsonEncode(_latin1(r.bytes!))}'];
  }
  final Uint8List want;
  if (input['write'] == 'ax25') {
    want = hexToBytes(expect['ax25_hex'] as String);
  } else if (expect['tnc2_hex'] != null) {
    want = hexToBytes(expect['tnc2_hex'] as String);
  } else {
    want = encodeUtf8(expect['tnc2'] as String);
  }
  return _hex(want) == _hex(r.bytes!)
      ? []
      : ['built ${jsonEncode(_latin1(r.bytes!))}, want ${jsonEncode(_latin1(want))}'];
}

List<String> _passThroughCheck(Map<String, dynamic> c, Result lenient, bool inner) {
  if (lenient.headerError != null) return ['the lenient decoder rejected the header'];
  final want = (inner ? c['pass_through_inner'] : c['pass_through']) as Map;
  var held = lenient.packet!;
  if (inner) {
    final data = lenient.packet!.data;
    if (data is! ThirdParty) return ['the case has pass_through_inner but the packet is not third-party'];
    held = data.packet;
  }
  final given = (inner ? c['pass_through_inner'] : c['pass_through']) as Map;
  if (given['header'] != null) {
    final h = given['header'] as Map;
    final path = ((h['path'] as List?) ?? held.path.map((e) => e.used ? '${e.address}*' : e.address).toList()).map((e) {
      final s = e.toString();
      return s.endsWith('*') ? PathEntry(s.substring(0, s.length - 1), true) : PathEntry(s, false);
    }).toList();
    held = AprsPacket(
      source: h['source']?.toString() ?? held.source,
      destination: h['destination']?.toString() ?? held.destination,
      path: path,
      information: Uint8List.fromList(held.information),
      data: held.data,
      diagnostics: held.diagnostics,
      qConstruct: held.qConstruct,
      device: held.device,
    );
  }
  final problems = <String>[];
  void run(String what, String Function() write, String? text, String? refusal) {
    if (text == null && refusal == null) return;
    try {
      final got = write();
      if (refusal != null) {
        problems.add('$what: expected a refusal ($refusal), wrote ${jsonEncode(got)}');
      } else if (got != text) {
        problems.add('$what: wrote ${jsonEncode(got)}, want ${jsonEncode(text)}');
      }
    } on AprsEncodeError catch (e) {
      if (refusal == null) {
        problems.add('$what: refused with ${e.code} (${e.message})');
      } else if (refusal != e.code) {
        problems.add('$what: refused with ${e.code} (${e.message}), want $refusal');
      }
    }
  }

  run('tnc2', () => packetToTnc2(held), want['tnc2'] as String?, want['tnc2_refusal'] as String?);
  run(
    'ax25',
    () => _hex(packetToAx25(held)).toUpperCase(),
    (want['ax25_hex'] as String?)?.toUpperCase(),
    want['ax25_refusal'] as String?,
  );
  return problems;
}

List<String> _deviceCheck(Map<String, dynamic> c, Result lenient) {
  if (lenient.headerError != null || (c['expect'] as Map)['device'] == null) return [];
  final device = lenient.packet!.device;
  final got = <String, dynamic>{};
  if (device?.vendor != null) got['vendor'] = device!.vendor;
  if (device?.model != null) got['model'] = device!.model;
  return differences(got, (c['expect'] as Map)['device'], 'device');
}

void main() {
  for (final cf in loadCases()) {
    group(cf.file, () {
      for (final c in cf.cases) {
        final input = c['input'] as Map;
        if (input['encode'] != null) {
          _check(c['id'] as String, 'encode', () => _fail(_encodeCheck(c)));
          continue;
        }
        if (input['build'] != null) {
          _check(c['id'] as String, 'build', () => _fail(_buildCheck(c)));
          continue;
        }
        final decInput = decodeInput(input.cast<String, dynamic>());
        _check(c['id'] as String, 'lenient', () {
          final lenient = decode(decInput, ParseOptions.lenient);
          _fail([...compareResult(lenient, (c['expect'] as Map).cast<String, dynamic>()), ..._deviceCheck(c, lenient)]);
        });
        _check(c['id'] as String, 'strict', () => _fail(checkStrict(decode(decInput, ParseOptions.strict), c)));
        final code = singleTolerance(c, _tolerable);
        if (code != null) {
          _toleranceRan++;
          final strict = c['strict'];
          final strictCode = strict != null && strict != 'same' ? (strict as Map)['rejected_by'] as String? : null;
          _check(c['id'] as String, 'tolerance', () {
            final r = decode(decInput, ParseOptions.lenient.without(code));
            if (strictCode == null || strictCode == code) {
              _fail(checkStrict(r, c));
            } else if (r.headerError != null) {
              _fail(['header rejected, want a reading with warning:$strictCode']);
            } else {
              final problems = <String>[];
              if (r.data?['type'] == 'unrecognized') problems.add('want a reading, got unrecognized');
              if (!r.diagnostics.contains('warning:$strictCode')) {
                problems.add('want warning:$strictCode among ${jsonEncode(r.diagnostics)}');
              }
              _fail(problems);
            }
          });
        }
        if (c['pass_through'] != null) {
          _check(
            c['id'] as String,
            'pass-through',
            () => _fail(_passThroughCheck(c, decode(decInput, ParseOptions.lenient), false)),
          );
        }
        if (c['pass_through_inner'] != null) {
          _check(
            c['id'] as String,
            'pass-through-inner',
            () => _fail(_passThroughCheck(c, decode(decInput, ParseOptions.lenient), true)),
          );
        }
        if (c['reencode'] != null) {
          _check(c['id'] as String, 'reencode', () => _fail(_reencodeCheck(c, decode(decInput, ParseOptions.lenient))));
        }
      }
    });
  }

  group('tolerance check coverage', () {
    test('runs on every case with exactly one tolerable code', () {
      expect(_toleranceRan, greaterThanOrEqualTo(726));
    });
  });
}
