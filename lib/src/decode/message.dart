// Messages, acks and rejects, bulletins, telemetry metadata and directed queries (APRS12c ch.
// 13-15).

import '../types.dart';
import 'context.dart';

/// Known directed query types (APRS12c ch. 15), longest first.
const List<String> DIRECTED_QUERY_TYPES = ['APRSD', 'APRSH', 'APRSM', 'APRSO', 'APRSP', 'APRSS', 'APRST', 'PING?'];

final RegExp MESSAGE_ID_RE = RegExp(r'^([A-Za-z0-9]{1,5})(?:[}]([A-Za-z0-9]{0,5}))?$');
final RegExp PLAIN_ID_RE = RegExp(r'^([A-Za-z0-9]{1,5})$');
// ack or rej, the ID, an optional reply-ack, and an optional message ID of its own.
final RegExp ACK_RE = RegExp(r'^(ack|rej)([A-Za-z0-9]{1,5})(?:[}]([A-Za-z0-9]{0,5}))?([{][A-Za-z0-9]{1,5})?$');
// A number: an optional -, digits with an optional point, and for a coefficient an exponent.
final RegExp COEFFICIENT_RE = RegExp(r'^-?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?$');
const List<String> METADATA_PREFIXES = ['PARM.', 'UNIT.', 'EQNS.', 'BITS.'];

String? _charAt(String s, int i) => i >= 0 && i < s.length ? s[i] : null;

String _slice(String s, int start, [int? end]) {
  final a = start < 0 ? 0 : (start > s.length ? s.length : start);
  final b = end == null ? s.length : (end < a ? a : (end > s.length ? s.length : end));
  return s.substring(a, b);
}

String _trimSpaces(String text) {
  var a = 0;
  var b = text.length;
  while (a < b && text[a] == ' ') {
    a++;
  }
  while (b > a && text[b - 1] == ' ') {
    b--;
  }
  return text.substring(a, b);
}

class _SplitText {
  final String text;
  String? messageId;
  String? replyAck;

  /// A `{` that does not start a message ID (`brace-in-message-text`).
  bool strayBrace;
  _SplitText(this.text, {this.messageId, required this.strayBrace});
}

/// Splits `text{id}ack` into its parts. Bulletins and telemetry metadata are not acknowledged, so
/// for them (`replyAcks` false) the reply-ack form is not an ID and stays in the text (vectors
/// interpretations.md, "Reply-acks are for messages").
_SplitText _splitMessageId(String text, bool replyAcks) {
  final brace = text.lastIndexOf('{');
  if (brace < 0) return _SplitText(text, strayBrace: false);
  final tail = text.substring(brace + 1);
  if (replyAcks) {
    final m = MESSAGE_ID_RE.firstMatch(tail);
    if (m == null) return _SplitText(text, strayBrace: true);
    final out = _SplitText(text.substring(0, brace), messageId: m.group(1)!, strayBrace: false);
    if (m.group(2) != null) out.replyAck = m.group(2);
    if (out.text.contains('{')) out.strayBrace = true;
    return out;
  }
  final m = PLAIN_ID_RE.firstMatch(tail);
  if (m == null) return _SplitText(text, strayBrace: true);
  final out = _SplitText(text.substring(0, brace), messageId: m.group(1)!, strayBrace: false);
  if (out.text.contains('{')) out.strayBrace = true;
  return out;
}

List<String> parseList(String body) {
  return body.split(',');
}

/// `:`: a message, or one of the things sent in message form.
AprsData decodeMessage(DecodeContext ctx, String s) {
  // When the tenth byte is :, the addressee is the nine bytes before it, whatever they hold.
  var colon = -1;
  if (s.length > 10 && s[10] == ':') {
    colon = 10;
  } else {
    if (_charAt(s, 1) == ':') ctx.fail('invalid-message');
    for (var k = 2; k <= 9 && k < s.length; k++) {
      if (s[k] == ':') {
        colon = k;
        break;
      }
    }
    if (colon < 0) ctx.fail('invalid-message');
    ctx.tolerate('unpadded-addressee');
  }
  final addressee = s.substring(1, colon).replaceAll(RegExp(r' +$'), '');
  if (addressee.isEmpty || !RegExp(r'^[\x20-\x7e]+$').hasMatch(addressee)) ctx.fail('invalid-message');
  if (RegExp(r'[ :]').hasMatch(addressee)) ctx.tolerate('invalid-addressee-characters');
  final body = s.substring(colon + 1);

  // Acks and rejects.
  final ack = ACK_RE.firstMatch(body);
  if (ack != null) {
    if (ack.group(4) != null) ctx.tolerate('message-id-on-ack');
    final replyAck = ack.group(3);
    if (ack.group(1) == 'ack') {
      return replyAck == null
          ? Ack(addressee: addressee, ackedId: ack.group(2)!)
          : Ack(addressee: addressee, ackedId: ack.group(2)!, replyAck: replyAck);
    }
    return replyAck == null
        ? Reject(addressee: addressee, rejectedId: ack.group(2)!)
        : Reject(addressee: addressee, rejectedId: ack.group(2)!, replyAck: replyAck);
  }

  // Bulletins and announcements.
  if (RegExp(r'^BLN[0-9]').hasMatch(addressee) ||
      RegExp(r'^BLN[A-Z]$').hasMatch(addressee) ||
      RegExp(r'^BLN[A-Z].').hasMatch(addressee)) {
    if (RegExp(r'^BLN[A-Z].').hasMatch(addressee)) ctx.tolerate('letter-group-bulletin');
    final split = _splitMessageId(body, false);
    if (split.strayBrace) ctx.tolerate('brace-in-message-text');
    final text = ctx.text(split.text);
    return Bulletin(addressee: addressee, text: text, messageId: split.messageId);
  }
  if (RegExp(r'^NWS[-_]').hasMatch(addressee)) {
    final split = _splitMessageId(body, false);
    if (split.strayBrace) ctx.tolerate('brace-in-message-text');
    final text = ctx.text(split.text);
    return NwsBulletin(addressee: addressee, text: text, messageId: split.messageId);
  }

  // Directed queries.
  if (body.startsWith('?')) {
    final query = directedQuery(ctx, addressee, body);
    if (query != null) return query;
  }

  // Telemetry metadata: its structure is checked before the text's encoding.
  if (METADATA_PREFIXES.contains(_slice(body, 0, 5))) {
    final meta = telemetryMetadata(ctx, addressee, body);
    if (meta != null) return meta;
  }

  final split = _splitMessageId(body, true);
  if (split.strayBrace) ctx.tolerate('brace-in-message-text');
  final text = ctx.text(split.text);
  return Message(
    addressee: addressee,
    text: text,
    messageId: split.messageId,
    replyAck: split.replyAck,
  );
}

AprsData? directedQuery(DecodeContext ctx, String addressee, String body) {
  final q = body.substring(1);
  if (q.contains('{')) {
    ctx.info('invalid-query');
    return null;
  }
  String? known;
  for (final t in DIRECTED_QUERY_TYPES) {
    if (q.startsWith(t)) {
      known = t;
      break;
    }
  }
  String? knownLower;
  final qUpper = q.toUpperCase();
  for (final t in DIRECTED_QUERY_TYPES) {
    if (qUpper.startsWith(t)) {
      knownLower = t;
      break;
    }
  }
  String queryType;
  var rest = '';
  if (known != null) {
    queryType = known;
    rest = q.substring(known.length);
  } else if (knownLower != null) {
    ctx.info('invalid-query');
    return null;
  } else {
    final m = RegExp(r'^([A-Z]+)(?= |$)').firstMatch(q);
    if (m == null) return null;
    queryType = m.group(1)!;
    rest = q.substring(queryType.length);
  }
  // One space between the type and the target is a separator, and spaces after the target are
  // padding (APRSH pads its target to 9 characters).
  if (rest.startsWith(' ')) rest = rest.substring(1);
  final target = rest.replaceAll(RegExp(r' +$'), '');
  if (target.isEmpty) return DirectedQuery(addressee: addressee, queryType: queryType);
  if (RegExp(r'^[A-Za-z0-9-]{1,9}$').hasMatch(target)) {
    return DirectedQuery(addressee: addressee, queryType: queryType, target: target);
  }
  ctx.info('invalid-query');
  return null;
}

/// Telemetry metadata sent as a message; `body` is the text's bytes, decoded once it is valid.
AprsData? telemetryMetadata(DecodeContext ctx, String addressee, String body) {
  // Metadata takes a message ID, but not the reply-ack form.
  final split = _splitMessageId(body, false);
  final binary = split.text;
  final messageId = split.messageId;
  final kind = _slice(binary, 0, 5);
  final rawBody = _slice(binary, 5);
  AprsData? invalid() {
    ctx.info('invalid-telemetry-metadata');
    return null;
  }

  void braces() {
    if (split.strayBrace) ctx.tolerate('brace-in-message-text');
  }

  if (kind == 'PARM.' || kind == 'UNIT.') {
    if (parseList(rawBody).length > 13) return invalid();
    braces();
    final list = parseList(ctx.text(rawBody));
    return kind == 'PARM.'
        ? TelemetryNames(addressee: addressee, names: list, messageId: messageId)
        : TelemetryUnits(addressee: addressee, units: list, messageId: messageId);
  }
  if (kind == 'EQNS.') {
    final list = parseList(rawBody);
    // Trailing empty entries (commas and spaces) are the list stopping.
    while (list.isNotEmpty && RegExp(r'^ *$').hasMatch(list.last)) {
      list.removeLast();
    }
    if (list.isEmpty || list.length > 15) return invalid();
    final texts = <String>[];
    final values = <num>[];
    for (final item in list) {
      // Spaces (U+0020 only) around a coefficient are padding (vectors interpretations.md,
      // "Numbers in telemetry").
      final t = _trimSpaces(item);
      if (!COEFFICIENT_RE.hasMatch(t)) return invalid();
      final v = double.tryParse(t);
      if (v == null || !v.isFinite) return invalid();
      texts.add(t);
      values.add(v);
    }
    braces();
    return TelemetryCoefficients(
      addressee: addressee,
      coefficients: values,
      coefficientsText: texts,
      messageId: messageId,
    );
  }
  final m = RegExp(r'^([01]{8})(?:,(.*))?$', dotAll: true).firstMatch(rawBody);
  if (m == null) return invalid();
  braces();
  final bits = TelemetryBits(addressee: addressee, bits: m.group(1)!);
  if (m.group(2) != null && m.group(2)!.isNotEmpty) bits.project = ctx.text(m.group(2)!);
  bits.messageId = messageId;
  return bits;
}
