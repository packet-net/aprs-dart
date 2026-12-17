// The public decoding functions.

import 'dart:typed_data';

import 'bytes.dart';
import 'decode/index.dart';
import 'deviceid.dart';
import 'diagnostics.dart';
import 'header.dart';
import 'types.dart';

AprsPacket assemble(ParsedHeader header, ParseOptions options) {
  final decoded = decodeInformation(header.info, header.destination, options);
  final packet = AprsPacket(
    source: header.source,
    destination: header.destination,
    path: header.path,
    information: Uint8List.fromList(header.info),
    data: decoded.data,
    diagnostics: [...header.diagnostics, ...decoded.diagnostics],
  );
  final q = findQConstruct(header.path);
  if (q != null) packet.qConstruct = q;
  final device = identifyDevice(decoded.data, header.destination);
  if (device != null) packet.device = device;
  return packet;
}

/// Decodes a TNC2 / APRS-IS line (`SOURCE>DEST,PATH:information`), as text or as the bytes
/// received. A string is taken as UTF-8.
///
/// Throws `AprsHeaderError` when the header is unusable; everything else is reported in the
/// packet's diagnostics, and data that cannot be decoded is `Unrecognized('malformed')`.
AprsPacket decodeTnc2(Object line, [ParseOptions? options]) {
  final opts = options ?? ParseOptions.lenient;
  final Uint8List bytes;
  if (line is String) {
    bytes = encodeUtf8(line);
  } else if (line is Uint8List) {
    bytes = line;
  } else if (line is List<int>) {
    bytes = Uint8List.fromList(line);
  } else {
    throw ArgumentError.value(line, 'line', 'expected a String or Uint8List');
  }
  return decodeTnc2Bytes(bytes, opts);
}

/// Decodes a TNC2 / APRS-IS line given as bytes.
AprsPacket decodeTnc2Bytes(Uint8List line, [ParseOptions? options]) {
  final opts = options ?? ParseOptions.lenient;
  return assemble(parseTnc2Header(line, opts), opts);
}

/// Decodes an AX.25 UI frame in KISS form: the address, control, PID and information fields,
/// with no flags and no FCS. Throws `AprsHeaderError` when it is not an APRS frame.
AprsPacket decodeAx25(Uint8List frame, [ParseOptions? options]) {
  final opts = options ?? ParseOptions.lenient;
  return assemble(parseAx25Frame(frame, opts), opts);
}

/// Decodes a KISS frame as read from a TNC: strips any FEND delimiters, undoes FESC escaping and
/// drops the port/command byte (which must be a data frame), then decodes the AX.25 frame.
///
/// Throws `AprsHeaderError` (`not-aprs-frame`) when the frame is empty or not a KISS data frame; otherwise as `decodeAx25`.
AprsPacket decodeKiss(Uint8List frame, [ParseOptions? options]) {
  final opts = options ?? ParseOptions.lenient;
  return decodeAx25(unwrapKiss(frame), opts);
}

/// Removes KISS framing: FEND delimiters, FESC escapes and the command byte.
///
/// Throws `AprsHeaderError` (`not-aprs-frame`) when the frame is empty or its command is not a data frame.
Uint8List unwrapKiss(Uint8List frame) {
  var start = 0;
  var end = frame.length;
  while (start < end && frame[start] == 0xc0) {
    start++;
  }
  while (end > start && frame[end - 1] == 0xc0) {
    end--;
  }
  final out = <int>[];
  for (var i = start; i < end; i++) {
    final b = frame[i];
    if (b == 0xc0) {
      // An unescaped FEND inside the frame delimits another frame, which this single-frame
      // decoder cannot return as one packet.
      throw AprsHeaderError([diagnostic('error', 'not-aprs-frame')]);
    }
    if (b == 0xdb) {
      if (i + 1 >= end) throw AprsHeaderError([diagnostic('error', 'not-aprs-frame')]);
      final n = frame[++i];
      if (n == 0xdc) {
        out.add(0xc0);
      } else if (n == 0xdd) {
        out.add(0xdb);
      } else {
        throw AprsHeaderError([diagnostic('error', 'not-aprs-frame')]);
      }
    } else {
      out.add(b);
    }
  }
  if (out.isEmpty || (out[0] & 0x0f) != 0) {
    throw AprsHeaderError([diagnostic('error', 'not-aprs-frame')]);
  }
  return Uint8List.fromList(out.sublist(1));
}
