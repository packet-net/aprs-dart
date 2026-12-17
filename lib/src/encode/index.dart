// The encoder: writes only what the spec allows and refuses anything else with a reason. Every
// information field leaves through `finish`, which ends in the read-back (`readback.dart`): the
// bytes are decoded and compared with the data given, the next equivalent form is tried if they do
// not match (a comment straight on, then after a `/`, then after a space), and the data is refused
// if none matches. The header writers (`tnc2BytesOf`, `ax25Of`) judge the header given and read
// their own header back the same way. Nothing decides whether either runs.

import 'dart:convert';
import 'dart:typed_data';

import '../bytes.dart';
import '../decode/index.dart';
import '../diagnostics.dart';
import '../header.dart';
import '../neutral.dart';
import '../types.dart';
import './common.dart';
import './other.dart';
import './position.dart';
import './readback.dart';
import './shape.dart';

export '../errors.dart' show AprsEncodeError;
export '../header.dart' show formatPath;
export './common.dart' show DEFAULT_DESTINATION;

/// An encoded information field, and for Mic-E the destination address it needs.
class EncodedInformation {
  /// The information field bytes.
  final Uint8List information;

  /// Mic-E only: the destination address, which carries half the position.
  final String? destination;
  const EncodedInformation({required this.information, this.destination});
}

/// What only a builder asks the encoder for, passed as an argument and kept on no object a caller
/// can see or copy: a Mic-E altitude goes in the Mic-E bytes first, whatever the data.
class WriteOptions {
  final bool micEBytesFirst;
  const WriteOptions({this.micEBytesFirst = false});
}

class _Attempt {
  String binary;
  String? destination;
  CompressionType? compression;
  _Attempt({required this.binary, this.destination, this.compression});
}

_Attempt _withCompression(Body b) {
  return b.compression != null ? _Attempt(binary: b.text, compression: b.compression) : _Attempt(binary: b.text);
}

/// The most bytes an information field holds (APRS12c ch. 3).
const int _maxInformationBytes = 256;

_Attempt _attempt(AprsData data, CommentMode mode, WriteOptions options, [String? altitudeForm]) {
  return collect(() => _attemptOnce(data, mode, options, altitudeForm));
}

const Set<String> _innerHeaderCodes = {
  'invalid-header',
  'invalid-address',
  'empty-destination',
  'empty-path-entry',
  'multiple-used-markers',
  'nul-padded-address',
  'invalid-ax25-address-characters',
};

/// Whether a number anywhere in the data, at any depth (a third-party packet's inner data and every
/// list included), is NaN or an infinity. Walked with a stack, once, so no field can be missed.
bool holdsNonFinite(Object? root) {
  final seen = Set<Object>.identity();
  final stack = <Object?>[root];
  while (stack.isNotEmpty) {
    final v = stack.removeLast();
    if (v == null) continue;
    if (v is num) {
      if (!v.isFinite) return true;
      continue;
    }
    if (v is String || v is bool) continue;
    if (v is Uint8List) continue;
    if (v is List) {
      for (final e in v) {
        stack.add(e);
      }
      continue;
    }
    if (v is Map) {
      for (final e in v.values) {
        stack.add(e);
      }
      continue;
    }
    if (!seen.add(v)) continue;

    void pushPositioned(PositionedFields f) {
      stack.addAll([
        f.latitude,
        f.longitude,
        f.ambiguity,
        f.symbol,
        f.compressed,
        f.compression,
        f.courseDegrees,
        f.speedKnots,
        f.altitudeFeet,
        f.phg,
        f.rangeMiles,
        f.dfs,
        f.area,
        f.dfBearing,
        f.storm,
        f.dao,
        f.telemetry,
        f.frequency,
        f.weather,
        f.signpost,
        f.comment,
      ]);
    }

    if (v is PositionReport) {
      stack.add(v.timestamp);
      stack.add(v.messaging);
      pushPositioned(v);
      continue;
    }
    if (v is MicEReport) {
      stack.addAll([
        v.micEMessage,
        v.oldData,
        v.altitudeInComment,
        v.typeCode,
        v.deviceSuffix,
        v.locator,
        v.legacyTelemetry,
        v.destinationSsid,
      ]);
      pushPositioned(v);
      continue;
    }
    if (v is ObjectReport) {
      stack.addAll([v.name, v.killed, v.timestamp]);
      pushPositioned(v);
      continue;
    }
    if (v is ItemReport) {
      stack.addAll([v.name, v.killed]);
      pushPositioned(v);
      continue;
    }
    if (v is PositionedFields) {
      pushPositioned(v);
      continue;
    }
    if (v is WeatherReport) {
      stack.addAll([v.timestamp, v.weather, v.comment]);
      continue;
    }
    if (v is Weather) {
      stack.addAll([
        v.windDirectionDegrees,
        v.windSpeedMph,
        v.windGustMph,
        v.temperatureF,
        v.rain1hIn,
        v.rain24hIn,
        v.rainMidnightIn,
        v.rainRaw,
        v.humidityPercent,
        v.pressureMbar,
        v.luminosityWM2,
        v.snow24hIn,
        v.extra,
      ]);
      continue;
    }
    if (v is Phg) {
      stack.addAll([v.power, v.height, v.gain, v.directivity, v.beaconsPerHour]);
      continue;
    }
    if (v is Dfs) {
      stack.addAll([v.strength, v.height, v.gain, v.directivity]);
      continue;
    }
    if (v is DfBearing) {
      stack.addAll([v.bearingDegrees, v.number, v.range, v.quality]);
      continue;
    }
    if (v is AreaObject) {
      stack.addAll([v.latOffset, v.lonOffset, v.corridorWidthMiles]);
      continue;
    }
    if (v is Storm) {
      stack.addAll([
        v.sustainedWindKnots,
        v.gustKnots,
        v.centralPressureMbar,
        v.hurricaneRadiusNm,
        v.tropicalStormRadiusNm,
        v.wholeGaleRadiusNm,
      ]);
      continue;
    }
    if (v is CommentTelemetry) {
      stack.addAll([v.sequence, v.analog, v.digital]);
      continue;
    }
    if (v is VoiceFrequency) {
      stack.addAll([v.mhz, v.toneValue, v.offsetKhz, v.range]);
      continue;
    }
    if (v is ExtraWeatherField) {
      stack.addAll([v.letter, v.value]);
      continue;
    }
    if (v is TelemetryReport) {
      stack.addAll([v.sequence, v.analog, v.analogText, v.bits, v.comment]);
      continue;
    }
    if (v is TelemetryCoefficients) {
      stack.addAll([v.addressee, v.coefficients, v.coefficientsText, v.messageId]);
      continue;
    }
    if (v is TelemetryNames) {
      stack.addAll([v.addressee, v.names, v.messageId]);
      continue;
    }
    if (v is TelemetryUnits) {
      stack.addAll([v.addressee, v.units, v.messageId]);
      continue;
    }
    if (v is TelemetryBits) {
      stack.addAll([v.addressee, v.bits, v.project, v.messageId]);
      continue;
    }
    if (v is NmeaSentence) {
      stack.addAll([
        v.sentence,
        v.hasChecksum,
        v.latitude,
        v.longitude,
        v.fix,
        v.courseDegrees,
        v.speedKnots,
        v.altitudeM,
        v.time,
        v.waypoint,
        v.comment,
      ]);
      continue;
    }
    if (v is Query) {
      stack.addAll([v.queryType, v.footprint]);
      continue;
    }
    if (v is QueryFootprint) {
      stack.addAll([v.latitude, v.longitude, v.radiusMiles, v.latitudeText, v.longitudeText]);
      continue;
    }
    if (v is ThirdParty) {
      stack.add(v.packet);
      continue;
    }
    if (v is AprsPacket) {
      stack.addAll([v.source, v.destination, v.path, v.data, v.diagnostics, v.qConstruct, v.device, v.thirdParty]);
      continue;
    }
    if (v is AgreloDf) {
      stack.addAll([v.bearingDegrees, v.quality]);
      continue;
    }
    if (v is StatusReport) {
      stack.addAll([v.timestamp, v.locator, v.symbol, v.beam, v.text]);
      continue;
    }
    if (v is Message) {
      stack.addAll([v.addressee, v.text, v.messageId, v.replyAck]);
      continue;
    }
    if (v is Ack) {
      stack.addAll([v.addressee, v.ackedId, v.messageId, v.replyAck]);
      continue;
    }
    if (v is Reject) {
      stack.addAll([v.addressee, v.rejectedId, v.messageId, v.replyAck]);
      continue;
    }
    if (v is Bulletin) {
      stack.addAll([v.addressee, v.text, v.messageId]);
      continue;
    }
    if (v is NwsBulletin) {
      stack.addAll([v.addressee, v.text, v.messageId]);
      continue;
    }
    if (v is DirectedQuery) {
      stack.addAll([v.addressee, v.queryType, v.target]);
      continue;
    }
    if (v is RawWeather) {
      stack.addAll([v.format, v.data]);
      continue;
    }
    if (v is MaidenheadBeacon) {
      stack.addAll([v.locator, v.comment]);
      continue;
    }
    if (v is Capabilities) {
      stack.add(v.capabilities);
      continue;
    }
    if (v is UserDefined) {
      stack.addAll([v.userId, v.packetType, v.data]);
      continue;
    }
    if (v is TestData) {
      stack.add(v.data);
      continue;
    }
    if (v is Unrecognized) {
      stack.add(v.reason);
      continue;
    }
    if (v is CompressionType) {
      stack.addAll([v.fix, v.source, v.origin]);
      continue;
    }
    if (v is Dao) {
      stack.addAll([v.datum, v.precision]);
      continue;
    }
    if (v is AprsSymbol) {
      stack.addAll([v.table, v.code]);
      continue;
    }
    if (v is AprsTimestamp) {
      stack.addAll([v.kind, v.month, v.day, v.hour, v.minute, v.second]);
      continue;
    }
    if (v is BeamHeading) {
      stack.addAll([v.headingCode, v.powerCode]);
      continue;
    }
    if (v is PathEntry) {
      stack.addAll([v.address, v.used]);
      continue;
    }
    if (v is QConstruct) {
      stack.addAll([v.construct, v.station]);
      continue;
    }
    if (v is DeviceInfo) {
      stack.addAll([v.vendor, v.model, v.className, v.os, v.features]);
      continue;
    }
    if (v is Diagnostic) {
      stack.addAll([v.severity, v.code, v.message]);
      continue;
    }
    if (v is ShapeFault) {
      stack.addAll([v.code, v.message]);
      continue;
    }
  }
  return false;
}

_Attempt _attemptOnce(AprsData data, CommentMode mode, WriteOptions options, [String? altitudeForm]) {
  // A number that is not a number is refused wherever it is, whatever the field: never compared as absent.
  if (holdsNonFinite(data)) flag('not-a-number', 'a value is NaN or an infinity');
  // A field the type has no place for is refused, not dropped.
  for (final k in strayFields(data)) {
    flag('field-not-allowed', 'a ${data.type} has no $k');
  }
  // A required field left out or of the wrong kind, held until the rest is checked.
  for (final e in pendingShapeFaults(data)) {
    flag(e.code, e.message);
  }
  // An undecoded value whose neutral form was malformed (missing or non-string type) reports the
  // shape fault itself, as the reference encoder does before refusing undecoded data.
  if (data is Unrecognized && data.shapeFaults.isNotEmpty) {
    final f = data.shapeFaults.first;
    refuse(f.code, f.message);
  }
  final Object? inner = data is PositionedFields
      ? data.weather
      : data is WeatherReport
      ? data.weather
      : null;
  for (final o in [data, inner]) {
    final why = givenTwiceReason(o);
    if (why != null) flag('value-given-twice', why);
  }
  switch (data.type) {
    case 'position':
      return _withCompression(encodePositionReport(data as PositionReport, mode));
    case 'object':
      return _withCompression(encodeObject(data as ObjectReport, mode));
    case 'item':
      return _withCompression(encodeItem(data as ItemReport, mode));
    case 'mic-e':
      {
        final m = encodeMicE(data as MicEReport, mode, altitudeForm, options.micEBytesFirst);
        return _Attempt(binary: m.text, destination: m.destination);
      }
    case 'weather':
      return _Attempt(binary: encodeWeatherReport(data as WeatherReport));
    case 'message':
      return _Attempt(binary: encodeMessage(data as Message));
    case 'ack':
    case 'reject':
      return _Attempt(binary: encodeAck(data));
    case 'bulletin':
    case 'nws-bulletin':
      return _Attempt(binary: encodeBulletin(data));
    case 'telemetry-names':
    case 'telemetry-units':
      return _Attempt(binary: encodeTelemetryNames(data));
    case 'telemetry-coefficients':
      return _Attempt(binary: encodeTelemetryCoefficients(data as TelemetryCoefficients));
    case 'telemetry-bits':
      return _Attempt(binary: encodeTelemetryBits(data as TelemetryBits));
    case 'directed-query':
      return _Attempt(binary: encodeDirectedQuery(data as DirectedQuery));
    case 'status':
      return _Attempt(binary: encodeStatus(data as StatusReport));
    case 'telemetry':
      return _Attempt(binary: encodeTelemetryReport(data as TelemetryReport));
    case 'raw-weather':
      return _Attempt(binary: encodeRawWeather(data as RawWeather));
    case 'nmea':
      return _Attempt(binary: encodeNmea(data as NmeaSentence));
    case 'maidenhead-beacon':
      return _Attempt(binary: encodeMaidenhead(data as MaidenheadBeacon));
    case 'query':
      return _Attempt(binary: encodeQuery(data as Query));
    case 'capabilities':
      return _Attempt(binary: encodeCapabilities(data as Capabilities));
    case 'third-party':
      {
        final tp = data as ThirdParty;
        // The original information field must not be changed (APRS12c ch. 17).
        // An inner packet built by hand, with no information field, is encoded from its data.
        final original = tp.packet.information;
        final inner = tp.packet.data;
        final asReceived = original.isNotEmpty || (inner is Unrecognized && inner.reason == 'empty');
        // The inner header is checked before the inner data: the header is written first.
        checkThirdPartyHeader(tp);
        // A defect the lenient decoder tolerated in the inner header is part of the data it read.
        if (tp.packet.diagnostics.any((x) => x.severity != 'info' && _innerHeaderCodes.contains(x.code))) {
          flag('invalid-third-party-header', 'the inner header has a defect that was tolerated when it was read');
        }
        // The inner packet is read under its own inner destination: an information field held with
        // a header it does not read as its data under, or Mic-E data whose inner destination is not
        // the one it computes, is not data this call can write (the computed destination is never
        // put in the place of the one given).
        Uint8List info;
        if (asReceived) {
          if (!readsAsHeld(original, tp.packet.destination, inner)) {
            flagLate(
              'not-encodable',
              'the inner data and the inner information field disagree: the field would read as other data under the destination ${jsonEncode(tp.packet.destination)}',
            );
          }
          info = original;
        } else {
          late EncodedInformation encoded;
          try {
            encoded = encodeInformation(inner);
          } on AprsEncodeError catch (e) {
            // Past every rule check, Mic-E data under a destination it does not compute is
            // not-encodable, which the Refusal reasons order puts before what the read-back found.
            if (inner is! MicEReport || refusalRank(e.code) < refusalRank('text-reads-as-field')) rethrow;
            final destination = _attempt(checkShape(inner), 'plain', const WriteOptions()).destination;
            if (destination == tp.packet.destination) rethrow;
            encoded = EncodedInformation(information: Uint8List(0), destination: destination);
          }
          if (encoded.destination != null && encoded.destination != tp.packet.destination) {
            flagLate(
              'not-encodable',
              'inner Mic-E data computes the destination ${encoded.destination}, not ${jsonEncode(tp.packet.destination)}',
            );
          }
          info = encoded.information;
        }
        return _Attempt(binary: encodeThirdParty(tp, bytesToBinary(info)));
      }
    case 'user-defined':
      return _Attempt(binary: encodeUserDefined(data as UserDefined));
    case 'test':
      return _Attempt(binary: encodeTest(data as TestData));
    case 'agrelo-df':
      return _Attempt(binary: encodeAgrelo(data as AgreloDf));
    case 'unrecognized':
      return refuse('not-encodable', 'unrecognized data has nothing to encode');
  }
  return refuse('not-encodable', 'there is no data of type ${data.type}');
}

/// Deep equality of neutral values, tolerating non-finite numbers (JSON encoding would throw).
bool _neutralEquals(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_neutralEquals(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_neutralEquals(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

/// Whether an information field, read under the destination it is written with, reads as the data
/// it is held with, for every kind of data. This refuses a held packet whose data, header or
/// information bytes no longer agree: a position whose latitude was changed, status text changed, an
/// inner packet re-addressed at any depth, or a Mic-E packet re-addressed to or from a Mic-E destination.
bool readsAsHeld(Uint8List information, String destinationWritten, AprsData heldData) {
  // The innermost level of a nest five or more deep is held as unrecognized for the unread fifth `}`:
  // on its own the field starts a third-party packet and reads as more than was held.
  if (heldData is Unrecognized && heldData.reason == 'malformed' && information.isNotEmpty && information[0] == 0x7d) {
    return true;
  }
  final decoded = decodeInformation(information, destinationWritten, ParseOptions.lenient).data;
  if (decoded.type != heldData.type) return false;
  final pair = _withoutUnreadLevel(heldData, decoded);
  final data = pair[0];
  final read = pair[1];
  // Data decoded from these bytes reads back exactly as held, whatever form the report is in (a
  // compressed report's range or wind in whole units in its comment is not rounded to cs steps).
  if (_neutralEquals(toNeutralData(read), toNeutralData(data))) return true;
  // Data a program made (a Mic-E report whose latitude lies between steps) reads back by the read-back's own allowances.
  return sameData(data, read);
}

/// A held level that is `unrecognized` for an unread fifth `}` matches whatever the field decodes to
/// there on its own (the inner packet of a nest five or more deep, written on its own): that level's
/// data and diagnostics are left out of both sides.
List<AprsData> _withoutUnreadLevel(AprsData held, AprsData read) {
  if (held is! ThirdParty || read is! ThirdParty) return [held, read];
  final h = held.packet;
  final r = read.packet;
  if (h.data is Unrecognized &&
      (h.data as Unrecognized).reason == 'malformed' &&
      h.diagnostics.any((d) => d.severity == 'error' && d.code == 'invalid-third-party')) {
    final blankData = Unrecognized('malformed');
    AprsPacket blank(AprsPacket p) => AprsPacket(
      source: p.source,
      destination: p.destination,
      path: p.path,
      information: p.information,
      data: blankData,
      diagnostics: [],
      qConstruct: p.qConstruct,
      device: p.device,
      thirdParty: p.thirdParty,
    );
    return [ThirdParty(blank(h)), ThirdParty(blank(r))];
  }
  final inner = _withoutUnreadLevel(h.data, r.data);
  if (identical(inner[0], h.data) && identical(inner[1], r.data)) return [held, read];
  AprsPacket copy(AprsPacket p, AprsData d) => AprsPacket(
    source: p.source,
    destination: p.destination,
    path: p.path,
    information: p.information,
    data: d,
    diagnostics: p.diagnostics,
    qConstruct: p.qConstruct,
    device: p.device,
    thirdParty: p.thirdParty,
  );
  return [ThirdParty(copy(h, inner[0])), ThirdParty(copy(r, inner[1]))];
}

/// Refuses (`not-encodable`) a held information field that reads as other data under the destination it is written with.
void checkReadsAsHeld(Uint8List information, String destination, AprsData data) {
  if (!readsAsHeld(information, destination, data)) {
    refuse(
      'not-encodable',
      'the data and the information field disagree: the field would read as other data under the destination ${jsonEncode(destination)}',
    );
  }
}

/// Encodes data as an information field. Mic-E also gives the destination address it computed.
/// Throws `AprsEncodeError`, with the reason, for anything the spec does not allow.
EncodedInformation encodeInformation(AprsData data) {
  return encodeInformationWith(data, const WriteOptions());
}

/// `encodeInformation` with what only a builder asks for; not part of the public API.
EncodedInformation encodeInformationWith(AprsData data, WriteOptions options) {
  return guarded(() => _encodeShaped(checkShape(data), options));
}

/// Whether the attempt reads back with the frequency it was given, fields and all (the choice between equivalent forms of a Mic-E comment).
bool _readsBackWithItsFrequency(AprsData data, _Attempt a) {
  if (data is! PositionedFields || data.frequency == null) return false;
  return readBack(data, a.binary, a.destination).every((p) => !p.text.startsWith('frequency'));
}

class _FormTry {
  final String? form;
  final CommentMode mode;
  const _FormTry(this.form, this.mode);
}

String? _commentOf(AprsData d) {
  if (d is PositionedFields) return d.comment;
  if (d is TelemetryReport) return d.comment;
  if (d is WeatherReport) return d.comment;
  if (d is NmeaSentence) return d.comment;
  if (d is MaidenheadBeacon) return d.comment;
  return null;
}

/// The one place bytes leave the encoder: the final read-back, then the size, in that order. Every
/// public function that writes an information field from data ends here, whatever the report.
EncodedInformation _finish(AprsData data, _Attempt first, WriteOptions options) {
  var problems = readBack(data, first.binary, first.destination);
  var chosen = first;
  if (problems.isNotEmpty) {
    // The next forms the Encoding rule names: the comment straight on to a frequency, then after
    // a /, then after a space; and for a Mic-E altitude written in the bytes, a /A= that holds it
    // exactly, each with the same three ways of joining the comment.
    // Free text after a frequency follows a space. It goes straight on to the frequency only
    // when the space would make it read as more frequency fields; when the frequency reads back
    // whole and the text does not (a Mic-E ' X' at the end is the device suffix), it takes a /.
    final hasComment = _commentOf(data) != null;
    final commentModes = data.type == 'mic-e' && _readsBackWithItsFrequency(data, first)
        ? ['delimited', 'joined', 'spaced']
        : ['joined', 'delimited', 'spaced'];
    final tries = <_FormTry>[];
    if (hasComment) {
      for (final mode in commentModes) {
        tries.add(_FormTry(null, mode));
      }
    }
    if (data.type == 'mic-e' && data is MicEReport && micEAltitudeHasNextForm(data, options.micEBytesFirst)) {
      tries.add(const _FormTry('text', 'plain'));
      if (hasComment) {
        for (final mode in commentModes) {
          tries.add(_FormTry('text', mode));
        }
      }
    }
    for (final t in tries) {
      _Attempt? next;
      try {
        next = _attempt(data, t.mode, options, t.form);
      } on AprsEncodeError {
        // Another form is tried.
      }
      if (next != null && next.binary != first.binary && readBack(data, next.binary, next.destination).isEmpty) {
        chosen = next;
        problems = [];
        break;
      }
    }
  }
  if (problems.isNotEmpty) {
    final firstProblem = firstRefusal(problems);
    refuse(firstProblem.code, 'it would not read back the same: ${problems.map((p) => p.text).join('; ')}');
  }
  // The size is the last check, on the bytes actually written: a record any other rule refuses
  // has been refused above, with that rule's code.
  if (chosen.binary.length > _maxInformationBytes) {
    throw AprsEncodeError(
      'the information field is ${chosen.binary.length} bytes; at most $_maxInformationBytes are allowed',
      'information-field-too-long',
    );
  }
  final information = binaryToBytes(chosen.binary);
  return chosen.destination != null
      ? EncodedInformation(information: information, destination: chosen.destination)
      : EncodedInformation(information: information);
}

EncodedInformation _encodeShaped(AprsData data, WriteOptions options) {
  return _finish(data, _attempt(data, 'plain', options), options);
}

/// A packet to encode.
class PacketToEncode {
  String source;

  /// The destination (tocall); ignored for Mic-E, which computes it. Defaults to `DEFAULT_DESTINATION` (`APZ001`).
  String? destination;

  /// Digipeater path, e.g. `['WIDE1-1', 'WIDE2-1']`; a trailing `*` marks an entry used, on every used entry.
  List<Object>? path;
  AprsData data;

  PacketToEncode({required this.source, this.destination, this.path, required this.data});
}

/// A path as entries: a string ending in `*` is a used entry, as the neutral header form writes it.
List<PathEntry> pathEntries(List<Object>? path) {
  final out = <PathEntry>[];
  if (path == null) return out;
  for (final e in path) {
    if (e is PathEntry) {
      out.add(PathEntry(e.address, e.used));
    } else if (e is String) {
      out.add(e.endsWith('*') ? PathEntry(e.substring(0, e.length - 1), true) : PathEntry(e, false));
    } else {
      throw FormatException('not a path entry: $e');
    }
  }
  return out;
}

String _pathText(PathEntry entry) {
  return entry.used ? '${entry.address}*' : entry.address;
}

/// The destination to check before the data is encoded: a Mic-E one is computed, and always valid.
String _givenDestination(PacketToEncode p) {
  return p.data.type == 'mic-e' ? DEFAULT_DESTINATION : (p.destination ?? DEFAULT_DESTINATION);
}

({String destination, Uint8List information, List<PathEntry> path}) _resolve(PacketToEncode p) {
  final encoded = encodeInformation(p.data);
  final destination = encoded.destination ?? p.destination ?? DEFAULT_DESTINATION;
  return (destination: destination, information: encoded.information, path: pathEntries(p.path ?? []));
}

/// Judges a header as it is given, before any data is looked at and whatever form is written:
/// `invalid-address` for a source, destination or path entry APRS-IS does not allow as an address,
/// then `invalid-path` for a path whose entry not marked used comes before one that is (no line or
/// frame reads that back, and no decoder gives it). A packet already held is written as received, so
/// its empty destination is let through here (`mayBeEmpty`): a TNC2 line carries it, a frame refuses it.
void checkHeaderAddresses(String source, String destination, List<Object>? path, [bool mayBeEmpty = false]) {
  if (!isAprsIsAddress(source)) {
    refuse('invalid-address', 'the source ${jsonEncode(source)} is not a valid address');
  }
  if (!(mayBeEmpty && destination == '') && !isAprsIsAddress(destination)) {
    refuse('invalid-address', 'the destination ${jsonEncode(destination)} is not a valid address');
  }
  final entries = pathEntries(path);
  for (final e in entries) {
    if (!isAprsIsAddress(e.address)) {
      refuse('invalid-address', 'the path entry ${jsonEncode(_pathText(e))} is not a valid address');
    }
  }
  var lastUsed = -1;
  for (var i = 0; i < entries.length; i++) {
    if (entries[i].used) lastUsed = i;
  }
  for (var i = 0; i < lastUsed; i++) {
    if (!entries[i].used) {
      refuse(
        'invalid-path',
        'the path entry ${jsonEncode(entries[i].address)} is not marked used but comes before a used one, and an entry before a used one is used: mark it used (${jsonEncode('${entries[i].address}*')})',
      );
    }
  }
}

/// Where a header read back differs from the header given: source, destination and path entry by
/// entry, each with its used mark, and no diagnostic. A decoded packet's empty destination (a
/// tolerated defect) is the one thing a header of a packet already held may carry that a header
/// written from data never does.
String? headerDifference(Object? read, String source, String destination, List<PathEntry> path) {
  late final String rSource;
  late final String rDestination;
  late final List<PathEntry> rPath;
  late final List<Diagnostic> rDiagnostics;
  if (read is ParsedHeader) {
    rSource = read.source;
    rDestination = read.destination;
    rPath = read.path;
    rDiagnostics = read.diagnostics;
  } else if (read is HeaderTextWithDiagnostics) {
    rSource = read.source;
    rDestination = read.destination;
    rPath = read.path;
    rDiagnostics = read.diagnostics;
  } else if (read is Map) {
    rSource = read['source']?.toString() ?? '';
    rDestination = read['destination']?.toString() ?? '';
    final rawPath = read['path'];
    rPath = <PathEntry>[];
    if (rawPath is List) {
      for (final e in rawPath) {
        if (e is PathEntry) {
          rPath.add(e);
        } else if (e is Map) {
          rPath.add(PathEntry(e['address']?.toString() ?? '', e['used'] == true));
        } else if (e is String) {
          rPath.add(e.endsWith('*') ? PathEntry(e.substring(0, e.length - 1), true) : PathEntry(e, false));
        }
      }
    }
    final rawDiags = read['diagnostics'];
    rDiagnostics = <Diagnostic>[];
    if (rawDiags is List) {
      for (final d in rawDiags) {
        if (d is Diagnostic) {
          rDiagnostics.add(d);
        } else if (d is Map) {
          rDiagnostics.add(
            Diagnostic(
              d['severity']?.toString() ?? 'error',
              d['code']?.toString() ?? '',
              d['message']?.toString() ?? '',
            ),
          );
        } else if (d is String) {
          final colon = d.indexOf(':');
          rDiagnostics.add(
            colon < 0 ? Diagnostic('error', d, d) : Diagnostic(d.substring(0, colon), d.substring(colon + 1), d),
          );
        }
      }
    }
  } else {
    final dynamic d = read;
    rSource = d.source as String;
    rDestination = d.destination as String;
    final rawPath = d.path as List;
    rPath = [
      for (final e in rawPath)
        e is PathEntry ? e : PathEntry((e as dynamic).address as String, (e as dynamic).used == true),
    ];
    final rawDiags = d.diagnostics as List;
    rDiagnostics = [for (final e in rawDiags) e as Diagnostic];
  }
  if (rSource != source) return 'the source would read back as ${jsonEncode(rSource)}';
  if (rDestination != destination) return 'the destination would read back as ${jsonEncode(rDestination)}';
  if (rPath.length != path.length) return 'the path would have ${rPath.length} entries, not ${path.length}';
  for (var i = 0; i < path.length; i++) {
    final given = path[i];
    final got = rPath[i];
    if (got.address != given.address || got.used != given.used) {
      return 'the path entry ${jsonEncode(_pathText(given))} would read back as ${jsonEncode(_pathText(got))}';
    }
  }
  final bad = rDiagnostics
      .where((d) => !(destination == '' && d.code == 'empty-destination'))
      .map(formatDiagnostic)
      .toList();
  if (bad.isNotEmpty) return 'the header would read back with ${bad.join(', ')}';
  return null;
}

/// Whether the information field holds a CR or LF before the line breaks at its very end, which a decoder takes off.
bool _holdsLineBreak(Uint8List information) {
  var end = information.length;
  while (end > 0 && (information[end - 1] == 0x0d || information[end - 1] == 0x0a)) {
    end--;
  }
  for (var i = 0; i < end; i++) {
    if (information[i] == 0x0d || information[i] == 0x0a) return true;
  }
  return false;
}

/// A TNC2 / APRS-IS line from a header and an information field. The header is judged as given
/// (`invalid-address`, `invalid-path`), written (`*` on the last used entry only) and read back as an
/// outer header is read, and refused `tnc2-cannot-carry` if it reads back as another. A line ends at a
/// CR or LF, so an information field holding one before its very end is refused `tnc2-cannot-carry`
/// too. The information field is otherwise written as it stands: an encoder's has passed its own
/// read-back, a received packet's is passed through.
Uint8List tnc2BytesOf(String source, String destination, List<Object>? path, Uint8List information) {
  final entries = pathEntries(path);
  checkHeaderAddresses(source, destination, entries, true);
  final header = formatTnc2Header(source, destination, entries);
  final read = readHeaderText(header, ParseOptions.lenient);
  if (read == null) refuse('tnc2-cannot-carry', 'the header ${jsonEncode(header)} would not read back');
  final why = headerDifference(read, source, destination, entries);
  if (why != null) refuse('tnc2-cannot-carry', 'a TNC2 line cannot carry this header: $why');
  if (_holdsLineBreak(information)) {
    refuse('tnc2-cannot-carry', 'a TNC2 line ends at a CR or LF, and the information field holds one before its end');
  }
  final headerBytes = binaryToBytes('$header:');
  final out = Uint8List(headerBytes.length + information.length);
  out.setRange(0, headerBytes.length, headerBytes);
  out.setRange(headerBytes.length, out.length, information);
  return out;
}

/// A TNC2 line as text; refuses an information field that is not UTF-8.
String tnc2TextOf(Uint8List bytes) {
  final text = decodeUtf8(bytes);
  if (text == null) {
    refuse('tnc2-cannot-carry', 'the information field is not UTF-8 text; use encodeTnc2Bytes');
  }
  return text;
}

/// Encodes a packet as the bytes of a TNC2 / APRS-IS line (the information field as sent).
///
/// Throws AprsEncodeError: `invalid-address` or `invalid-path` for the header given, before the data
/// is looked at; the data's own refusals; then `tnc2-cannot-carry` when a line cannot carry it (the
/// header reads back as another, or the information field holds a CR or LF before its end).
Uint8List encodeTnc2Bytes(PacketToEncode p) {
  return guarded(() {
    // An address APRS-IS does not allow comes first; a header the line cannot carry after the data.
    checkHeaderAddresses(p.source, _givenDestination(p), p.path ?? []);
    final r = _resolve(p);
    checkHeaderAddresses(p.source, r.destination, r.path);
    return tnc2BytesOf(p.source, r.destination, r.path, r.information);
  });
}

/// Encodes a packet as a TNC2 / APRS-IS line of text. User-defined data that is not UTF-8 has no
/// text form (`tnc2-cannot-carry`); use `encodeTnc2Bytes` for that. Throws as `encodeTnc2Bytes` does.
String encodeTnc2(PacketToEncode p) {
  return tnc2TextOf(encodeTnc2Bytes(p));
}

List<int> _ax25Address(String text, bool last, bool flag) {
  // A frame never carries an empty address: a held packet's empty destination is refused, not written as spaces.
  if (text == '') refuse('ax25-cannot-carry', 'an AX.25 frame cannot carry an empty address');
  final m = RegExp(r'^([A-Z0-9]{1,6})(?:-([0-9]{1,2}))?$').firstMatch(text);
  if (m == null) refuse('ax25-cannot-carry', '${jsonEncode(text)} is not an AX.25 address');
  final ssidText = m.group(2);
  if (ssidText != null && ssidText.startsWith('0')) {
    refuse(
      'ax25-cannot-carry',
      '${jsonEncode(text)} has a leading zero or a zero in its SSID, which a frame would give back without it',
    );
  }
  final ssid = ssidText == null ? 0 : int.parse(ssidText);
  if (ssid > 15) refuse('ax25-cannot-carry', '${jsonEncode(text)} has an SSID over 15');
  final call = m.group(1)!.padRight(6, ' ');
  final out = <int>[];
  for (final c in call.codeUnits) {
    out.add(c << 1);
  }
  out.add(0x60 | (ssid << 1) | (flag ? 0x80 : 0) | (last ? 1 : 0));
  return out;
}

/// An AX.25 UI frame from a header and an information field: the header is judged as given
/// (`invalid-address`, `invalid-path`), the addresses are written (the H bit on every used entry) and
/// read back, and refused `ax25-cannot-carry` if a call, an SSID or the path cannot be carried or they
/// read back as another header (an empty destination included). The information field is written as
/// it stands, a CR or LF in it too, as for `tnc2BytesOf`.
Uint8List ax25Of(String source, String destination, List<Object>? path, Uint8List information) {
  final entries = pathEntries(path);
  checkHeaderAddresses(source, destination, entries, true);
  if (entries.length > 8) refuse('ax25-cannot-carry', 'AX.25 allows at most 8 digipeaters');
  final bytes = <int>[];
  bytes.addAll(_ax25Address(destination, false, true));
  bytes.addAll(_ax25Address(source, entries.isEmpty, false));
  for (var i = 0; i < entries.length; i++) {
    final e = entries[i];
    bytes.addAll(_ax25Address(e.address, i == entries.length - 1, e.used));
  }
  bytes.add(0x03);
  bytes.add(0xf0);
  late ParsedHeader read;
  try {
    read = parseAx25Frame(Uint8List.fromList(bytes), ParseOptions.lenient);
  } on AprsHeaderError catch (e) {
    refuse('ax25-cannot-carry', 'the addresses would not read back: ${e.message}');
  }
  final why = headerDifference(read, source, destination, entries);
  if (why != null) refuse('ax25-cannot-carry', 'an AX.25 frame cannot carry this header: $why');
  bytes.addAll(information);
  return Uint8List.fromList(bytes);
}

/// Encodes a packet as an AX.25 UI frame in KISS form (no flags, no FCS).
///
/// Throws AprsEncodeError as `encodeTnc2Bytes` does, with `ax25-cannot-carry` last, when a frame cannot
/// carry the header: a call over six characters or in lower case, an SSID over 15, more than 8 path entries.
Uint8List encodeAx25(PacketToEncode p) {
  return guarded(() {
    // An address APRS-IS does not allow comes first; a header the frame cannot carry after the data.
    checkHeaderAddresses(p.source, _givenDestination(p), p.path ?? []);
    final r = _resolve(p);
    return ax25Of(p.source, r.destination, r.path, r.information);
  });
}

/// Wraps an AX.25 frame for a KISS TNC: FEND, a data command on `port`, escaping, FEND. Not an encoder: the frame is passed through as it stands, with no size check. Throws RangeError unless `port` is an integer 0-15.
Uint8List wrapKiss(Uint8List frame, [num port = 0]) {
  if (!port.isFinite || port != port.truncate() || port < 0 || port > 15) {
    throw RangeError('a KISS port is 0-15');
  }
  final p = port.toInt();
  final out = <int>[0xc0, (p & 0x0f) << 4];
  for (final b in frame) {
    if (b == 0xc0) {
      out.addAll([0xdb, 0xdc]);
    } else if (b == 0xdb) {
      out.addAll([0xdb, 0xdd]);
    } else {
      out.add(b);
    }
  }
  out.add(0xc0);
  return Uint8List.fromList(out);
}
