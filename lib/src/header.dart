// The packet header: TNC2 text (`SOURCE>DEST,PATH:`) and AX.25 frames in KISS form.

import 'dart:typed_data';

import 'bytes.dart';
import 'diagnostics.dart';
import 'types.dart';

/// Thrown when a packet's header is unusable, so nothing can be decoded.
class AprsHeaderError implements Exception {
  /// Why: the diagnostics, the last of them the error.
  final List<Diagnostic> diagnostics;

  AprsHeaderError(this.diagnostics);

  String get message => diagnostics.isEmpty ? 'The header is unusable.' : diagnostics.last.message;

  @override
  String toString() => message;
}

/// A parsed header and the information field that follows it.
class ParsedHeader {
  final String source;
  final String destination;
  final List<PathEntry> path;
  final Uint8List info;
  final List<Diagnostic> diagnostics;

  ParsedHeader({
    required this.source,
    required this.destination,
    required this.path,
    required this.info,
    required this.diagnostics,
  });
}

class _HeaderRejected implements Exception {
  final String code;
  _HeaderRejected(this.code);
}

void _tolerate(ParseOptions options, List<Diagnostic> diags, String code) {
  if (options.tolerates(code)) {
    diags.add(diagnostic('warning', code));
  } else {
    diags.add(diagnostic('error', code));
    throw _HeaderRejected(code);
  }
}

Never _fail(List<Diagnostic> diags, String code) {
  diags.add(diagnostic('error', code));
  throw _HeaderRejected(code);
}

final RegExp _aprsIsAddress = RegExp(r'^[A-Za-z0-9-]{1,9}$');

/// Whether [text] is a valid APRS-IS address: 1-9 letters, digits or `-`.
bool isAprsIsAddress(String text) => _aprsIsAddress.hasMatch(text);

/// Parses a TNC2 header from the bytes of a line; `info` is everything after the first `:`.
/// Throws [AprsHeaderError] when the header is unusable.
ParsedHeader parseTnc2Header(Uint8List line, ParseOptions options) {
  final diags = <Diagnostic>[];
  try {
    final colon = line.indexOf(0x3a);
    if (colon < 0) _fail(diags, 'invalid-header');
    final header = bytesToBinary(line, 0, colon);
    final info = Uint8List.fromList(line.sublist(colon + 1));
    final parsed = parseHeaderText(header, options, diags);
    return ParsedHeader(
      source: parsed.source,
      destination: parsed.destination,
      path: parsed.path,
      info: info,
      diagnostics: diags,
    );
  } on _HeaderRejected {
    throw AprsHeaderError(diags);
  }
}

/// A third-party source: 1-9 printable ASCII characters (APRS12c ch. 17); `>` and `:` end it.
final RegExp _thirdPartySource = RegExp(r'^[\x20-\x7e]{1,9}$');

/// Parses `SOURCE>DEST,PATH` (without the colon). Used for TNC2 lines and third-party headers,
/// whose source need not be an APRS-IS address (`thirdParty`).
HeaderText parseHeaderText(String header, ParseOptions options, List<Diagnostic> diags, [bool thirdParty = false]) {
  final gt = header.indexOf('>');
  if (gt < 0) _fail(diags, 'invalid-header');
  final source = header.substring(0, gt);
  if (source.isEmpty) _fail(diags, 'invalid-header');
  if (!(thirdParty ? _thirdPartySource : _aprsIsAddress).hasMatch(source)) _fail(diags, 'invalid-address');
  final parts = header.substring(gt + 1).split(',');
  final destination = parts[0];
  if (destination.isEmpty) {
    _tolerate(options, diags, 'empty-destination');
  } else if (!_aprsIsAddress.hasMatch(destination)) {
    _fail(diags, 'invalid-address');
  }
  final raw = <_RawPath>[];
  for (var i = 1; i < parts.length; i++) {
    var entry = parts[i];
    var marked = false;
    if (entry.endsWith('*')) {
      marked = true;
      entry = entry.substring(0, entry.length - 1);
    }
    if (entry.isEmpty && !marked) {
      _tolerate(options, diags, 'empty-path-entry');
      continue;
    }
    if (!_aprsIsAddress.hasMatch(entry)) _fail(diags, 'invalid-address');
    raw.add(_RawPath(entry, marked));
  }
  final markedCount = raw.where((e) => e.marked).length;
  if (markedCount > 1) _tolerate(options, diags, 'multiple-used-markers');
  return HeaderText(source, destination, _markUsed(raw));
}

class HeaderText {
  final String source;
  final String destination;
  final List<PathEntry> path;
  const HeaderText(this.source, this.destination, this.path);
}

class _RawPath {
  final String address;
  final bool marked;
  const _RawPath(this.address, this.marked);
}

/// Reads a header as written (`SOURCE>DEST,PATH`, no colon) back, as a user's decode of a line
/// carrying it reads it: the outer header rules, whatever the packet's origin, so a third-party
/// packet's inner source `a b` is not an address here. `null` if it is unusable or would end at
/// a colon.
HeaderTextWithDiagnostics? readHeaderText(String header, ParseOptions options) {
  if (header.contains(':')) return null;
  final diags = <Diagnostic>[];
  try {
    final parsed = parseHeaderText(header, options, diags);
    return HeaderTextWithDiagnostics(parsed.source, parsed.destination, parsed.path, diags);
  } on _HeaderRejected {
    return null;
  }
}

class HeaderTextWithDiagnostics {
  final String source;
  final String destination;
  final List<PathEntry> path;
  final List<Diagnostic> diagnostics;
  const HeaderTextWithDiagnostics(this.source, this.destination, this.path, this.diagnostics);
}

List<PathEntry> _markUsed(List<_RawPath> raw) {
  var last = -1;
  for (var i = 0; i < raw.length; i++) {
    if (raw[i].marked) last = i;
  }
  return [
    for (var i = 0; i < raw.length; i++) PathEntry(raw[i].address, i <= last),
  ];
}

/// Formats a path as TNC2 text: only the last used entry is marked with `*`. Display only, as
/// [formatTnc2Header]: nothing is checked.
String formatPath(List<PathEntry> path) {
  var last = -1;
  for (var i = 0; i < path.length; i++) {
    if (path[i].used) last = i;
  }
  final out = <String>[];
  for (var i = 0; i < path.length; i++) {
    out.add(i == last ? '${path[i].address}*' : path[i].address);
  }
  return out.join(',');
}

/// Formats a header as TNC2 text, without the colon (`*` on the last used entry only). This is for
/// display and for building text, not a writer: it checks nothing and never refuses.
String formatTnc2Header(String source, String destination, List<PathEntry> path) {
  return path.isEmpty ? '$source>$destination' : '$source>$destination,${formatPath(path)}';
}

final RegExp _qConstruct = RegExp(r'^qA[A-Za-z]$');

/// The APRS-IS q-construct in a path, and the station after it.
QConstruct? findQConstruct(List<PathEntry> path) {
  for (var i = 0; i < path.length; i++) {
    final address = path[i].address;
    if (_qConstruct.hasMatch(address)) {
      final station = i + 1 < path.length ? path[i + 1].address : null;
      return QConstruct(address, station);
    }
  }
  return null;
}

class _Ax25Address {
  final String text;
  final bool flag;
  final bool last;
  const _Ax25Address(this.text, this.flag, this.last);
}

_Ax25Address _decodeAx25Address(
  Uint8List frame,
  int offset,
  String role,
  ParseOptions options,
  List<Diagnostic> diags,
) {
  final chars = <int>[];
  for (var i = 0; i < 6; i++) {
    chars.add(frame[offset + i] >> 1);
  }
  var end = 6;
  while (end > 0 && (chars[end - 1] == 0x20 || chars[end - 1] == 0x00)) {
    end--;
  }
  final nulPadded = chars.sublist(end).contains(0x00);
  var lower = false;
  final call = StringBuffer();
  for (var i = 0; i < end; i++) {
    final c = chars[i];
    if (c >= 0x61 && c <= 0x7a) {
      lower = true;
    } else if (!((c >= 0x41 && c <= 0x5a) || (c >= 0x30 && c <= 0x39))) {
      _fail(diags, 'invalid-address');
    }
    call.writeCharCode(c);
  }
  if (nulPadded) _tolerate(options, diags, 'nul-padded-address');
  final ssidByte = frame[offset + 6];
  final flag = (ssidByte & 0x80) != 0;
  final last = (ssidByte & 0x01) != 0;
  final callText = call.toString();
  if (callText.isEmpty) {
    if (role == 'source') _fail(diags, 'invalid-address');
    _tolerate(options, diags, role == 'destination' ? 'empty-destination' : 'empty-path-entry');
    return _Ax25Address('', flag, last);
  }
  if (lower) _tolerate(options, diags, 'invalid-ax25-address-characters');
  final ssid = (ssidByte >> 1) & 0x0f;
  return _Ax25Address(ssid == 0 ? callText : '$callText-$ssid', flag, last);
}

/// Parses an AX.25 UI frame in KISS form (no flags, no FCS). Throws [AprsHeaderError] when it is
/// not an APRS frame.
ParsedHeader parseAx25Frame(Uint8List frame, ParseOptions options) {
  final diags = <Diagnostic>[];
  try {
    final addresses = <_Ax25Address>[];
    var offset = 0;
    while (true) {
      if (offset + 7 > frame.length) _fail(diags, 'not-aprs-frame');
      final role = addresses.isEmpty
          ? 'destination'
          : addresses.length == 1
              ? 'source'
              : 'path';
      final address = _decodeAx25Address(frame, offset, role, options, diags);
      addresses.add(address);
      offset += 7;
      if (address.last) break;
    }
    if (addresses.length < 2) _fail(diags, 'not-aprs-frame');
    if (addresses.length > 10) _fail(diags, 'too-many-digipeaters');
    if (offset + 2 > frame.length) _fail(diags, 'not-aprs-frame');
    final control = frame[offset];
    final pid = frame[offset + 1];
    if ((control & ~0x10) != 0x03 || pid != 0xf0) _fail(diags, 'not-aprs-frame');
    final dest = addresses[0];
    final src = addresses[1];
    final digis = addresses.sublist(2);
    final raw = [for (final d in digis) _RawPath(d.text, d.flag)];
    final path = _markUsed(raw).where((e) => e.address.isNotEmpty).toList();
    return ParsedHeader(
      source: src.text,
      destination: dest.text,
      path: path,
      info: Uint8List.fromList(frame.sublist(offset + 2)),
      diagnostics: diags,
    );
  } on _HeaderRejected {
    throw AprsHeaderError(diags);
  }
}
