// Encoding everything that is not a position: messages and what is sent in message form, status,
// telemetry, queries, capabilities, and the rest.

import 'dart:convert';

import '../bytes.dart';
import '../decode/message.dart';
import '../decode/other.dart';
import '../header.dart';
import '../types.dart';
import './common.dart';

final RegExp _messageIdRe = RegExp(r'^[A-Za-z0-9]{1,5}$');
final RegExp _replyAckRe = RegExp(r'^[A-Za-z0-9]{0,5}$');
final RegExp _footprintValueRe = RegExp(r'^(?: ?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)|-(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+))$');

String _addressee(String a) {
  if (a.isEmpty || a.length > 9) {
    flag('invalid-addressee', 'the addressee ${jsonEncode(a)} is not 1-9 characters');
  }
  if (!RegExp(r'^[\x21-\x7e]+$').hasMatch(a) || a.contains(':')) {
    flag('invalid-addressee', 'the addressee has characters that cannot appear in one');
  }
  return a.padRight(9, ' ');
}

String _messageId(String? given, String? replyAck) {
  // Empty and absent are one value: an empty message ID is no message ID.
  final id = given == '' ? null : given;
  if (id == null) {
    if (replyAck != null) {
      // A reply-ack wrong on its own is wrong whatever else is given.
      if (!_replyAckRe.hasMatch(replyAck)) flag('invalid-message-id', 'a reply-ack is 0-5 letters or digits');
      flag('missing-field', 'a reply-ack goes with a message ID');
    }
    return '';
  }
  if (!_messageIdRe.hasMatch(id)) flag('invalid-message-id', 'a message ID is 1-5 letters or digits');
  if (replyAck == null) return '{$id';
  if (!_replyAckRe.hasMatch(replyAck)) flag('invalid-message-id', 'a reply-ack is 0-5 letters or digits');
  return '{$id}$replyAck';
}

String _messageText(String text, [String what = 'message text']) {
  if (text.contains('{')) flag('invalid-character', '$what cannot contain {, which starts a message ID');
  if (text.runes.length > 67) flag('too-long', '$what is over 67 characters');
  return freeText(text, what);
}

String encodeMessage(Message d) {
  if (hasEmptyMessageId(d)) flag('invalid-message-id', 'a message ID is 1-5 letters or digits, not empty');
  // An addressee that makes the line a bulletin is not the form a message needs.
  if (RegExp(r'^(?:BLN[0-9A-Z]|NWS[-_])').hasMatch(d.addressee)) {
    flag('invalid-addressee', 'a message addressee cannot start BLN or NWS-, which make a bulletin');
  }
  return ':${_addressee(d.addressee)}:${_messageText(d.text)}${_messageId(d.messageId, d.replyAck)}';
}

String encodeAck(AprsData d) {
  if (d is! Ack && d is! Reject) {
    throw ArgumentError('encodeAck needs an Ack or Reject');
  }
  final String? messageId = d is Ack ? d.messageId : (d as Reject).messageId;
  if (messageId != null) flag('field-not-allowed', 'an ack or rej has no message ID of its own');
  final type = d.type;
  final id = d is Ack ? d.ackedId : (d as Reject).rejectedId;
  final addresseeText = d is Ack ? d.addressee : (d as Reject).addressee;
  final replyAck = d is Ack ? d.replyAck : (d as Reject).replyAck;
  if (!_messageIdRe.hasMatch(id)) flag('invalid-message-id', 'the acked message ID is 1-5 letters or digits');
  var out = ':${_addressee(addresseeText)}:${type == 'ack' ? 'ack' : 'rej'}$id';
  if (replyAck != null) {
    if (!_replyAckRe.hasMatch(replyAck)) flag('invalid-message-id', 'a reply-ack is 0-5 letters or digits');
    out += '}$replyAck';
  }
  return out;
}

String encodeBulletin(AprsData d) {
  if (d is! Bulletin && d is! NwsBulletin) {
    throw ArgumentError('encodeBulletin needs a Bulletin or NwsBulletin');
  }
  final isBulletin = d is Bulletin;
  final addresseeText = d is Bulletin ? d.addressee : (d as NwsBulletin).addressee;
  final text = d is Bulletin ? d.text : (d as NwsBulletin).text;
  final messageId = d is Bulletin ? d.messageId : (d as NwsBulletin).messageId;
  if (isBulletin) {
    if (!RegExp(r'^BLN[0-9A-Z]').hasMatch(addresseeText)) {
      flag('invalid-addressee', 'a bulletin addressee is BLN then a digit or letter');
    }
    if (RegExp(r'^BLN[A-Z].').hasMatch(addresseeText)) {
      flag('invalid-addressee', 'a group bulletin has a digit after BLN');
    }
    if (text.contains('{')) flag('invalid-character', 'bulletin text is up to 67 characters, without {');
    if (text.runes.length > 67) flag('too-long', 'bulletin text is up to 67 characters, without {');
  } else {
    if (!RegExp(r'^NWS[-_]').hasMatch(addresseeText)) {
      flag('invalid-addressee', 'an NWS bulletin addressee starts NWS-');
    }
    if (text.contains('{')) flag('invalid-character', 'bulletin text cannot contain {');
  }
  return ':${_addressee(addresseeText)}:${freeText(text, 'bulletin text')}${_messageId(messageId, null)}';
}

String _listItem(String item, String what) {
  if (item.contains(',')) flag('invalid-character', 'a telemetry $what cannot contain a comma');
  return item;
}

String encodeTelemetryNames(AprsData d) {
  if (d is! TelemetryNames && d is! TelemetryUnits) {
    throw ArgumentError('encodeTelemetryNames needs TelemetryNames or TelemetryUnits');
  }
  final isNames = d is TelemetryNames;
  final list = d is TelemetryNames ? d.names : (d as TelemetryUnits).units;
  final what = isNames ? 'name' : 'unit';
  if (list.isEmpty) flag('too-long', 'telemetry ${what}s need at least one');
  if (list.length > 13) flag('too-long', 'telemetry ${what}s are at most 13 (5 analog, 8 digital)');
  final body = (isNames ? 'PARM.' : 'UNIT.') + list.map((n) => _listItem(n, what)).join(',');
  if (body.contains('{')) flag('invalid-character', 'telemetry metadata cannot contain {');
  final addresseeText = d is TelemetryNames ? d.addressee : (d as TelemetryUnits).addressee;
  final messageId = d is TelemetryNames ? d.messageId : (d as TelemetryUnits).messageId;
  return ':${_addressee(addresseeText)}:${freeText(body, 'telemetry metadata')}${_messageId(messageId, null)}';
}

String encodeTelemetryCoefficients(TelemetryCoefficients d) {
  final list = d.coefficients;
  if (list.isEmpty || list.length > 15) {
    flag('too-long', 'telemetry coefficients are 1-15 numbers (a, b, c for five channels)');
  }
  final texts = <String>[];
  for (var i = 0; i < list.length; i++) {
    final v = list[i];
    final textList = d.coefficientsText;
    final t = textList != null && i < textList.length ? textList[i] : null;
    texts.add(t != null && _textNumberEquals(t, v) ? t : numberText(v));
  }
  return ':${_addressee(d.addressee)}:EQNS.${texts.join(',')}${_messageId(d.messageId, null)}';
}

/// `Number(text) === v` for the numeric text values the decoder produces.
bool _textNumberEquals(String text, num v) {
  final n = _numberFromText(text);
  return n != null && n == v;
}

num? _numberFromText(String text) {
  final s = text.trim();
  if (s.isEmpty) return 0;
  return num.tryParse(s);
}

String encodeTelemetryBits(TelemetryBits d) {
  if (!RegExp(r'^[01]{8}$').hasMatch(d.bits)) {
    flag('malformed', 'telemetry bit sense is eight 0/1 characters');
  }
  var body = 'BITS.${d.bits}';
  final project = d.project;
  if (project != null && project.isNotEmpty) {
    if (project.runes.length > 23) flag('too-long', 'a telemetry project title is at most 23 characters');
    if (project.contains('{')) flag('invalid-character', 'a telemetry project title cannot contain {');
    body += ',$project';
  }
  return ':${_addressee(d.addressee)}:${freeText(body, 'the project title')}${_messageId(d.messageId, null)}';
}

String encodeDirectedQuery(DirectedQuery d) {
  // Absent text is empty text, so a query with no type has an invalid one (vectors interpretations.md).
  if (!RegExp(r'^(?:[A-Z]+|PING\?)$').hasMatch(d.queryType)) {
    flag('invalid-code', 'a query type is upper-case letters');
  }
  var out = ':${_addressee(d.addressee)}:?${d.queryType}';
  // An empty target is no target.
  final target = d.target;
  if (target != null && target != '') {
    if (!RegExp(r'^[A-Za-z0-9-]{1,9}$').hasMatch(target)) {
      flag('invalid-addressee', 'a query target is one callsign');
    }
    // A type the spec defines is followed straight by the target, an APRSH target padded to 9
    // characters; any other type has no fixed length, so its target follows one space.
    if (!DIRECTED_QUERY_TYPES.contains(d.queryType)) {
      out += ' $target';
    } else {
      out += d.queryType == 'APRSH' ? target.padRight(9, ' ') : target;
    }
  }
  return out;
}

String encodeStatus(StatusReport d) {
  var out = '>';
  final timestamp = d.timestamp;
  if (timestamp != null) {
    if (timestamp.kind != 'dhm-zulu') {
      flag('invalid-timestamp', 'a status timestamp is day/hour/minute zulu');
    } else if (!isValidTimestamp(timestamp)) {
      flag('invalid-timestamp', 'the timestamp is out of range');
    }
    if (d.locator != null) flag('field-not-allowed', 'a status report with a locator has no timestamp');
    if (timestamp.kind == 'dhm-zulu') {
      out += '${pad(timestamp.day, 2)}${pad(timestamp.hour, 2)}${pad(timestamp.minute, 2)}z';
    }
  }
  final text = d.text ?? '';
  final locator = d.locator;
  if (locator != null) {
    if (!RegExp(r'^[A-R]{2}[0-9]{2}(?:[A-X]{2})?$').hasMatch(locator)) {
      flag('malformed', 'the locator is 4 or 6 characters, upper case');
    }
    final symbol = d.symbol;
    if (symbol == null) {
      flag('missing-field', 'a status locator is followed by a symbol');
    } else {
      checkSymbol(symbol);
      out += locator + symbol.table + symbol.code;
    }
    if (text.isNotEmpty || d.beam != null) out += ' ';
  } else if (d.symbol != null) {
    flag('missing-field', 'a status symbol goes with a locator');
  }
  out += freeText(text, 'status text');
  final beam = d.beam;
  if (beam != null) {
    if (!RegExp(r'^[0-9A-Z]$').hasMatch(beam.headingCode) || !RegExp(r'^[1-9:;<=>?@A-K]$').hasMatch(beam.powerCode)) {
      flag('invalid-code', 'beam heading is 0-9 or A-Z, and power 1-9 or :-K');
    }
    out += '^${beam.headingCode}${beam.powerCode}';
  }
  return out;
}

final RegExp _telemetrySequenceRe = RegExp(r'^[A-Za-z0-9]+$');

String encodeTelemetryReport(TelemetryReport d) {
  final sequence = d.sequence;
  if (sequence == null) {
    flag('missing-field', 'a telemetry report has a sequence');
  } else if (sequence != 'MIC' && (!_telemetrySequenceRe.hasMatch(sequence) || sequence.startsWith('MIC'))) {
    flag(
      'malformed',
      'a telemetry sequence is letters and digits, or MIC itself; one that starts with MIC is not written',
    );
  }
  final seqText = sequence ?? '';
  if (seqText == 'MIC' && d.analog.isNotEmpty && d.analog[0] == null) {
    flag('value-has-no-form', 'T#MIC cannot start with an empty channel');
  }
  if (d.analog.length < 5) {
    flag('malformed', 'a telemetry report has five analog values');
  } else if (d.analog.length > 5) {
    flag('too-long', 'a telemetry report has five analog values');
  }
  final bits = d.bits ?? '';
  if (d.bits == null) {
    flag('missing-field', 'a telemetry report has eight 0/1 bits');
  } else if (!RegExp(r'^[01]{8}$').hasMatch(bits)) {
    flag('malformed', 'a telemetry report has eight 0/1 bits');
  }
  final values = <String>[];
  for (var i = 0; i < d.analog.length; i++) {
    final v = d.analog[i];
    if (v == null) {
      values.add('');
      continue;
    }
    final textList = d.analogText;
    final t = textList != null && i < textList.length ? textList[i] : null;
    if (t != null && _textNumberEquals(t, v)) {
      values.add(t);
      continue;
    }
    // The classic form: three digits, 000-999 (APRS12c ch. 13).
    values.add(isWholeNumber(v) && v >= 0 && v <= 999 ? pad(v, 3) : numberText(v));
  }
  final seq = seqText == 'MIC' ? 'MIC' : '$seqText,';
  return 'T#$seq${values.join(',')},$bits${freeText(d.comment ?? '', 'the comment')}';
}

const Map<String, String> _rawPrefix = {
  'peet-bros-hash': '#',
  'peet-bros-star': '*',
  'ultimeter-packet': r'$ULTW',
  'ultimeter-logging': '!!',
};

String encodeRawWeather(RawWeather d) {
  final data = d.data ?? '';
  if (!RegExp(r'^[\x20-\x7e]*$').hasMatch(data)) {
    flag('invalid-character', 'raw weather data is printable ASCII');
  }
  return (_rawPrefix[d.format] ?? 'undefined') + data;
}

String encodeNmea(NmeaSentence d) {
  // A field given as NaN or an infinity is not-a-number, the check that compares it with the sentence included.
  for (final v in [d.latitude, d.longitude, d.courseDegrees, d.speedKnots, d.altitudeM]) {
    if (v != null && !v.isFinite) flag('not-a-number', 'an NMEA field is not a number');
  }
  final parts = splitNmea(d.sentence);
  if (parts == null || parts.rest.isNotEmpty) {
    flag('invalid-nmea', 'not an NMEA 0183 sentence');
  } else if (!parts.checksumOk) {
    flag('invalid-nmea', "the NMEA sentence's checksum does not match");
  }
  final comment = d.comment ?? '';
  if (parts != null && comment.isNotEmpty && !parts.hasChecksum) {
    flag('invalid-nmea', 'a comment after an NMEA sentence needs the checksum that ends the sentence');
  }
  return '\$${d.sentence}${freeText(comment, 'the comment')}';
}

String encodeMaidenhead(MaidenheadBeacon d) {
  if (!RegExp(r'^[A-R]{2}[0-9]{2}(?:[A-X]{2})?$').hasMatch(d.locator)) {
    flag('malformed', 'the locator is 4 or 6 characters, upper case');
  }
  return '[${d.locator}]${freeText(d.comment ?? '', 'the comment')}';
}

String encodeQuery(Query d) {
  // Absent text is empty text, so a query with no type has an invalid one (vectors interpretations.md).
  if (!RegExp(r'^[A-Z]+$').hasMatch(d.queryType)) {
    flag('invalid-code', 'a query type is upper-case letters');
  }
  var out = '?${d.queryType}?';
  final f = d.footprint;
  if (f != null) {
    if (!(f.latitude >= -90 && f.latitude <= 90) || !(f.longitude >= -180 && f.longitude <= 180)) {
      flag(numberFault(!f.latitude.isFinite ? f.latitude : f.longitude), 'the footprint is out of range');
    }
    // Each value as sent, a leading space or its absence included, when that is the value (vectors
    // rulings, E1); otherwise one that is not negative, 0 included, after a space (APRS12c ch. 15;
    // vectors rulings, F11, F15).
    String? asSent(String? text, num v) {
      if (text == null || !_footprintValueRe.hasMatch(text)) return null;
      final n = _numberFromText(text);
      return n != null && n == v ? text : null;
    }

    String value(num v) => v < 0 ? numberText(v) : ' ${numberText(v)}';
    final lat = asSent(f.latitudeText, f.latitude) ?? value(f.latitude);
    final lon = asSent(f.longitudeText, f.longitude) ?? value(f.longitude);
    out += '$lat,$lon,${pad(whole(f.radiusMiles, 0, 9999, 'radius'), 4)}';
  }
  return out;
}

/// A control character: below U+0020, or U+007F.
final RegExp _controlRe = RegExp(r'[\x00-\x1f\x7f]');

String encodeCapabilities(Capabilities d) {
  if (d.capabilities.isEmpty) flag('missing-field', 'capabilities need at least one item');
  // Anything that would not read back the same (vectors interpretations.md, "Station
  // capabilities: items, tokens and values") is refused.
  final items = <String>[];
  for (final c in d.capabilities) {
    final token = c.isEmpty ? '' : c[0];
    if (token.isEmpty || RegExp(r'[ ,=]').hasMatch(token) || _controlRe.hasMatch(token)) {
      flag('malformed', 'a capability token is not empty and has no space, control character, comma or =');
    }
    if (c.length == 1) {
      items.add(token);
      continue;
    }
    final value = c.length > 1 ? c[1] : '';
    if (value.contains(',') || _controlRe.hasMatch(value)) {
      flag(
        'invalid-character',
        'a capability value has no comma or control character, and does not start or end with a space',
      );
    }
    if (value.startsWith(' ') || value.endsWith(' ')) {
      flag(
        'padding-space',
        'a capability value has no comma or control character, and does not start or end with a space',
      );
    }
    items.add('$token=$value');
  }
  return '<${encodeUtf8Binary(items.join(','))}';
}

bool _endsLineBreak(String s) {
  if (s.isEmpty) return false;
  final c = s.codeUnitAt(s.length - 1);
  return c == 0x0d || c == 0x0a;
}

String encodeUserDefined(UserDefined d) {
  if (d.userId.length != 1 || d.packetType.length != 1) {
    flag('too-long', 'a user ID and packet type are one character each');
  }
  final data = d.data ?? '';
  if (RegExp(r'[^\x00-\xff]').hasMatch(data)) {
    flag('invalid-character', 'user-defined data is bytes (U+0000-U+00FF)');
  }
  if (_endsLineBreak(data)) {
    flag('invalid-character', 'user-defined data cannot end in a line break');
  }
  return '{${d.userId}${d.packetType}$data';
}

String encodeTest(TestData d) {
  // Data: a CR or LF inside is written (a line refuses it, `tnc2-cannot-carry`); only data ending in one has no form.
  final data = d.data ?? '';
  if (_endsLineBreak(data)) flag('invalid-character', 'test data cannot end in a line break');
  return ',${encodeUtf8Binary(data)}';
}

String encodeAgrelo(AgreloDf d) {
  return '%${pad(whole(d.bearingDegrees, 0, 360, 'bearing'), 3)}/${numberString(exact(d.quality, 0, 9, 'quality'))}';
}

/// Checks a third-party packet's inner header, which is written before the inner data.
void checkThirdPartyHeader(ThirdParty d) {
  final p = d.packet;
  // The source is 1-9 printable ASCII characters other than > and : (APRS12c ch. 17); the
  // destination and path are APRS-IS addresses.
  if (!RegExp(r'^[\x20-\x39\x3b-\x3d\x3f-\x7e]{1,9}$').hasMatch(p.source)) {
    flag('invalid-third-party-header', 'a third-party source is 1-9 printable ASCII characters other than > and :');
  }
  if (!isAprsIsAddress(p.destination)) {
    flag('invalid-third-party-header', 'the third-party destination is not a valid address');
  }
  for (final e in p.path) {
    if (!isAprsIsAddress(e.address)) {
      flag('invalid-third-party-header', 'the third-party path entry ${jsonEncode(e.address)} is not a valid address');
    }
  }
  // A path entry before a used one is used, so one not marked would read back marked.
  var lastUsed = -1;
  for (var i = 0; i < p.path.length; i++) {
    if (p.path[i].used) lastUsed = i;
  }
  if (lastUsed > 0 && p.path.sublist(0, lastUsed).any((e) => !e.used)) {
    flag('invalid-third-party-header', 'a third-party path entry before a used one is used too');
  }
}

/// The third-party header and the encapsulated packet's information field.
String encodeThirdParty(ThirdParty d, String innerInfo) {
  final p = d.packet;
  final header = p.path.isNotEmpty
      ? '${p.source}>${p.destination},${formatPath(p.path)}'
      : '${p.source}>${p.destination}';
  return '}$header:$innerInfo';
}
