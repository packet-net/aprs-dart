// The information field decoder: picks the format by the data type identifier.

import 'dart:typed_data';

import '../bytes.dart';
import '../diagnostics.dart';
import '../deviceid.dart';
import '../header.dart';
import '../types.dart';
import 'context.dart';
import 'message.dart';
import 'other.dart';
import 'positioned.dart';
import 'reports.dart';

/// The result of decoding an information field.
class DecodedInformation {
  final AprsData data;
  final List<Diagnostic> diagnostics;

  DecodedInformation(this.data, this.diagnostics);
}

/// Decodes an information field; `destination` matters for Mic-E. `options` default to lenient.
DecodedInformation decodeInformation(Uint8List information, String destination, [ParseOptions? options]) {
  return decodeInformationAt(information, destination, options ?? ParseOptions.lenient, 0);
}

/// How many third-party headers a decoder reads, one inside another (vectors interpretations.md).
const int MAX_THIRD_PARTY_DEPTH = 4;

/// Decodes an information field enclosed in `depth` third-party headers.
DecodedInformation decodeInformationAt(
  Uint8List information,
  String destination,
  ParseOptions options,
  int depth,
) {
  final info = information;
  final ctx = DecodeContext(options, destination);
  AprsData data;
  try {
    var end = info.length;
    while (end > 0 && (info[end - 1] == 0x0d || info[end - 1] == 0x0a)) {
      end--;
    }
    if (end < info.length) ctx.tolerate('trailing-line-break');
    data = dispatch(ctx, bytesToBinary(info, 0, end), options, depth);
  } on Rejected {
    data = Unrecognized('malformed');
  }
  return DecodedInformation(data, ctx.diagnostics);
}

AprsData dispatch(DecodeContext ctx, String s, ParseOptions options, int depth) {
  if (s.isEmpty) return Unrecognized('empty');
  switch (s[0]) {
    case '!':
      if (s.length > 1 && s[1] == '!') return decodeRawWeather(ctx, s.substring(2), 'ultimeter-logging');
      return decodePositionReport(ctx, s);
    case '=':
    case '/':
    case '@':
      return decodePositionReport(ctx, s);
    case '`':
    case "'":
    case '\x1c':
    case '\x1d':
      return decodeMicE(ctx, s);
    case ';':
      return decodeObject(ctx, s);
    case ')':
      return decodeItem(ctx, s);
    case ':':
      return decodeMessage(ctx, s);
    case '>':
      return decodeStatus(ctx, s);
    case '<':
      return decodeCapabilities(ctx, s);
    case '?':
      return decodeQuery(ctx, s);
    case 'T':
      return decodeTelemetry(ctx, s);
    case '_':
      return decodePositionlessWeather(ctx, s);
    case '#':
      return decodeRawWeather(ctx, s.substring(1), 'peet-bros-hash');
    case '*':
      return decodeRawWeather(ctx, s.substring(1), 'peet-bros-star');
    case r'$':
      return decodeDollar(ctx, s);
    case '%':
      return decodeAgrelo(ctx, s);
    case '{':
      return decodeUserDefined(ctx, s);
    case '}':
      return decodeThirdParty(ctx, s, options, depth);
    case ',':
      return decodeTest(ctx, s);
    case '[':
      return decodeMaidenhead(ctx, s);
    case '&':
    case '+':
    case '.':
      ctx.info('reserved-data-type');
      return Unrecognized('reserved-data-type');
    default:
      // The obsolete TNC beacon rule: a ! position anywhere in the first 40 characters.
      final bang = s.indexOf('!');
      if (bang > 0 && bang < 40 && positionDecodesAt(ctx, s, bang + 1) && ctx.allows('position-not-at-start')) {
        return decodePositionReport(ctx, s.substring(bang));
      }
      ctx.info('not-aprs');
      return Unrecognized('not-aprs');
  }
}

ThirdParty decodeThirdParty(DecodeContext ctx, String s, ParseOptions options, int depth) {
  // Third-party packets nest at most four deep: a fifth `}` is not read.
  if (depth >= MAX_THIRD_PARTY_DEPTH) ctx.fail('invalid-third-party');
  final body = s.substring(1);
  final colon = body.indexOf(':');
  if (colon < 0) ctx.fail('invalid-third-party');
  final headerDiags = <Diagnostic>[];
  HeaderText header;
  try {
    header = parseHeaderText(body.substring(0, colon), options, headerDiags, true);
  } catch (_) {
    return ctx.fail('invalid-third-party');
  }
  final info = binaryToBytes(body.substring(colon + 1));
  final inner = decodeInformationAt(info, header.destination, options, depth + 1);
  final packet = AprsPacket(
    source: header.source,
    destination: header.destination,
    path: header.path,
    information: info,
    data: inner.data,
    diagnostics: [...headerDiags, ...inner.diagnostics],
    thirdParty: true,
  );
  // The inner packet has its device too, from its own destination (vectors rulings, A2).
  final device = identifyDevice(inner.data, header.destination);
  if (device != null) packet.device = device;
  // A q-construct is read only in the outer header: the third-party path is kept as sent.
  return ThirdParty(packet);
}
