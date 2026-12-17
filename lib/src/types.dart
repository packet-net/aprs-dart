// The APRS data model: one class per data type, joined by the sealed base class `AprsData`.
// Quantities keep the units APRS sends them in, with the unit in the name; nothing is converted.
//
// Enumeration-like fields use the kebab-case strings of the conformance vectors' data form:
// timestamps, compression types, Mic-E messages, tone types and the rest.

import 'dart:typed_data';

import 'diagnostics.dart';
import 'errors.dart';

/// A display symbol: the table (`/`, `\`, or an overlay character) and the code.
class AprsSymbol {
  /// `/` for the primary table, `\` for the alternate one, or an overlay `0`-`9` or `A`-`Z`.
  final String table;

  /// The symbol code, a printable ASCII character.
  final String code;

  const AprsSymbol(this.table, this.code);

  @override
  String toString() => '$table$code';

  @override
  bool operator ==(Object other) => other is AprsSymbol && other.table == table && other.code == code;

  @override
  int get hashCode => Object.hash(table, code);
}

/// A timestamp, as sent. `dhm-zulu` is `092345z`, `dhm-local` is `092345/`, `hms` is `234517h`,
/// `mdhm` (positionless weather) is `10090556`.
class AprsTimestamp {
  /// `dhm-zulu`, `dhm-local`, `hms` or `mdhm`.
  String kind;
  int month;
  int day;
  int hour;
  int minute;
  int second;

  AprsTimestamp(this.kind, {this.month = 0, this.day = 0, this.hour = 0, this.minute = 0, this.second = 0});

  @override
  String toString() {
    String p(int n) => n.toString().padLeft(2, '0');
    switch (kind) {
      case 'dhm-zulu':
        return '${p(day)}${p(hour)}${p(minute)}z';
      case 'dhm-local':
        return '${p(day)}${p(hour)}${p(minute)}/';
      case 'hms':
        return '${p(hour)}${p(minute)}${p(second)}h';
      case 'mdhm':
        return '${p(month)}${p(day)}${p(hour)}${p(minute)}';
    }
    return '';
  }
}

/// A compressed position's type byte (APRS12c ch. 9).
class CompressionType {
  String fix; // old, current
  String source; // other, gll, gga, rmc
  String origin; // compressed, tnc-beacon-text, software, reserved3, kpc3, pico, other-tracker, digipeater-conversion

  CompressionType({required this.fix, required this.source, required this.origin});
}

/// Power, effective antenna height, gain and directivity codes, as sent (APRS12c ch. 7).
class Phg {
  /// Power code 0-9: power in watts is the code squared.
  num power;

  /// Height code, `0` and on through the ASCII table: height in feet is 10 x 2^code.
  num height;

  /// Gain code 0-9, in dBi.
  num gain;

  /// Directivity code 0-9: 0 is omni, 1-8 are 45-360 degrees.
  num directivity;

  /// PHGR: beacons per hour (1-9, then A-Z for 10 and on).
  num? beaconsPerHour;

  Phg({this.power = 0, this.height = 0, this.gain = 0, this.directivity = 0, this.beaconsPerHour});
}

/// Omni-DF signal strength, effective antenna height, gain and directivity codes (APRS12c ch. 7).
class Dfs {
  num strength;
  num height;
  num gain;
  num directivity;

  Dfs({this.strength = 0, this.height = 0, this.gain = 0, this.directivity = 0});
}

/// DF bearing and number/range/quality (APRS12c ch. 7).
class DfBearing {
  num bearingDegrees;
  num number;
  num range;
  num quality;

  DfBearing({this.bearingDegrees = 0, this.number = 0, this.range = 0, this.quality = 0});
}

/// An area object (the `\l` symbol), offsets as sent (APRS12c ch. 11).
class AreaObject {
  /// open-circle, line-down-right, open-ellipse, open-triangle, open-box, filled-circle,
  /// line-down-left, filled-ellipse, filled-triangle, filled-box.
  String shape;

  /// black, blue, green, cyan, red, violet, yellow, gray, and the `-low` variants.
  String color;
  num latOffset;
  num lonOffset;
  num? corridorWidthMiles;

  AreaObject(
      {required this.shape, required this.color, this.latOffset = 0, this.lonOffset = 0, this.corridorWidthMiles});
}

/// Storm data (APRS12c ch. 12).
class Storm {
  /// tropical-storm, hurricane, tropical-depression.
  String type;
  num? sustainedWindKnots;
  num? gustKnots;
  num? centralPressureMbar;
  num? hurricaneRadiusNm;
  num? tropicalStormRadiusNm;
  num? wholeGaleRadiusNm;

  Storm({
    required this.type,
    this.sustainedWindKnots,
    this.gustKnots,
    this.centralPressureMbar,
    this.hurricaneRadiusNm,
    this.tropicalStormRadiusNm,
    this.wholeGaleRadiusNm,
  });
}

/// The `!DAO!` datum and precision (APRS12c ch. 5).
class Dao {
  /// The datum: a letter, upper case (`W` is WGS84), or a digit for a local datum.
  String datum;

  /// `none`, `thousandths` or `base91`.
  String precision;

  Dao({this.datum = 'W', this.precision = 'none'});
}

/// Base-91 comment telemetry (APRS12c ch. 13).
class CommentTelemetry {
  /// Sequence number, 0-8280.
  num sequence;

  /// One to five analog values, 0-8280.
  List<num> analog;

  /// The eight binary channels as a number, 0-255, B1 the least significant bit.
  num? digital;

  CommentTelemetry({this.sequence = 0, List<num>? analog, this.digital}) : analog = analog ?? [];
}

/// An APRS 1.2 voice frequency (APRS12c ch. 18).
class VoiceFrequency {
  num mhz;

  /// `off`, `tone`, `ctcss`, `dcs` or `tone-burst`.
  String? tone;

  /// Tone in Hz without the tenths, or the DCS code. Absent for `off` and `tone-burst`.
  num? toneValue;

  /// Transmit offset in kHz.
  num? offsetKhz;

  /// Nominal range, in miles unless `rangeKm`.
  num? range;
  bool rangeKm;

  /// Narrow modulation (a lower-case tone letter).
  bool narrow;

  /// Sent as `FFF.FF MHz`, to the nearest 10 kHz.
  bool tenKhzResolution;

  VoiceFrequency({
    this.mhz = 0,
    this.tone,
    this.toneValue,
    this.offsetKhz,
    this.range,
    this.rangeKm = false,
    this.narrow = false,
    this.tenKhzResolution = false,
  });
}

/// An extra weather field: a letter the spec does not define, and its value as sent.
class ExtraWeatherField {
  String letter;
  String value;

  ExtraWeatherField({this.letter = '', this.value = ''});
}

/// Weather data (APRS12c ch. 12), in the units sent.
class Weather {
  num? windDirectionDegrees;
  num? windSpeedMph;
  num? windGustMph;
  num? temperatureF;
  num? rain1hIn;
  num? rain24hIn;
  num? rainMidnightIn;

  /// The raw rain counter (`#`).
  num? rainRaw;
  num? humidityPercent;
  num? pressureMbar;
  num? luminosityWM2;
  num? snow24hIn;

  /// The APRS software type letter.
  String? software;

  /// The weather station unit type, 2-4 characters.
  String? unit;
  List<ExtraWeatherField>? extra;

  /// Set by a builder when a value was given in two units.
  String? givenTwiceReason;

  Weather({
    this.windDirectionDegrees,
    this.windSpeedMph,
    this.windGustMph,
    this.temperatureF,
    this.rain1hIn,
    this.rain24hIn,
    this.rainMidnightIn,
    this.rainRaw,
    this.humidityPercent,
    this.pressureMbar,
    this.luminosityWM2,
    this.snow24hIn,
    this.software,
    this.unit,
    this.extra,
  });
}

/// Everything the data model's hidden metadata carries.
abstract class AprsData {
  /// The data type's id in the neutral form, e.g. `position`.
  String get type;

  /// Shape faults held from neutral data until the rest of the data is checked.
  List<ShapeFault> shapeFaults = [];

  /// Fields the neutral form gave that this type has no place for.
  Set<String> strayFields = {};

  /// A builder note that a value was given in two units.
  String? givenTwiceReason;

  /// Whether a builder was given an empty message ID, which it refuses.
  bool emptyMessageId = false;
}

/// The fields positions, Mic-E reports, objects and items share.
class PositionedFields extends AprsData {
  /// Degrees, north positive, with any `!DAO!` applied; the centre of an ambiguous position.
  num latitude;

  /// Degrees, east positive.
  num longitude;

  /// How many digits were blanked, 1-4.
  num? ambiguity;
  AprsSymbol symbol;

  /// Sent in compressed form (APRS12c ch. 9).
  bool compressed;
  CompressionType? compression;
  num? courseDegrees;
  num? speedKnots;
  num? altitudeFeet;
  Phg? phg;
  num? rangeMiles;
  Dfs? dfs;
  AreaObject? area;
  DfBearing? dfBearing;
  Storm? storm;
  Dao? dao;
  CommentTelemetry? telemetry;
  VoiceFrequency? frequency;
  Weather? weather;

  /// A signpost's 1-3 characters (the `\m` symbol).
  String? signpost;

  /// The free text left once every structured element is lifted out.
  String? comment;

  PositionedFields({
    this.latitude = 0,
    this.longitude = 0,
    this.ambiguity,
    this.symbol = const AprsSymbol('', ''),
    this.compressed = false,
    this.compression,
    this.courseDegrees,
    this.speedKnots,
    this.altitudeFeet,
    this.phg,
    this.rangeMiles,
    this.dfs,
    this.area,
    this.dfBearing,
    this.storm,
    this.dao,
    this.telemetry,
    this.frequency,
    this.weather,
    this.signpost,
    this.comment,
  });

  @override
  String get type => '';

  void copyPositionedFrom(PositionedFields o) {
    latitude = o.latitude;
    longitude = o.longitude;
    ambiguity = o.ambiguity;
    symbol = o.symbol;
    compressed = o.compressed;
    compression = o.compression;
    courseDegrees = o.courseDegrees;
    speedKnots = o.speedKnots;
    altitudeFeet = o.altitudeFeet;
    phg = o.phg;
    rangeMiles = o.rangeMiles;
    dfs = o.dfs;
    area = o.area;
    dfBearing = o.dfBearing;
    storm = o.storm;
    dao = o.dao;
    telemetry = o.telemetry;
    frequency = o.frequency;
    weather = o.weather;
    signpost = o.signpost;
    comment = o.comment;
  }
}

/// Base for data types that carry a position.
abstract class PositionedData extends PositionedFields {
  PositionedData({
    super.latitude,
    super.longitude,
    super.ambiguity,
    super.symbol,
    super.compressed,
    super.compression,
    super.courseDegrees,
    super.speedKnots,
    super.altitudeFeet,
    super.phg,
    super.rangeMiles,
    super.dfs,
    super.area,
    super.dfBearing,
    super.storm,
    super.dao,
    super.telemetry,
    super.frequency,
    super.weather,
    super.signpost,
    super.comment,
  });
}

/// A position report (`!`, `=`, `/`, `@`).
class PositionReport extends PositionedData {
  AprsTimestamp? timestamp;

  /// The sender is messaging capable (`=` or `@`).
  bool messaging;

  PositionReport({
    super.latitude,
    super.longitude,
    super.ambiguity,
    super.symbol,
    super.compressed,
    super.compression,
    super.courseDegrees,
    super.speedKnots,
    super.altitudeFeet,
    super.phg,
    super.rangeMiles,
    super.dfs,
    super.area,
    super.dfBearing,
    super.storm,
    super.dao,
    super.telemetry,
    super.frequency,
    super.weather,
    super.signpost,
    super.comment,
    this.timestamp,
    this.messaging = false,
  });

  @override
  String get type => 'position';
}

/// A Mic-E report: position in the destination address and the information field.
class MicEReport extends PositionedData {
  /// off-duty, en-route, in-service, returning, committed, special, priority, emergency,
  /// custom0-custom6, unknown.
  String micEMessage;

  /// `'` rather than `` ` ``: old GPS data.
  bool oldData;

  /// Where the altitude was written: `true` for a `/A=` in the status text (feet), left out when
  /// it was in the Mic-E altitude bytes (metres).
  bool altitudeInComment;

  /// The device type code before the status text: `` ` ``, `'`, `>`, `]` or a space.
  String? typeCode;

  /// The device suffix at the end of the status text, when the device database knows it.
  String? deviceSuffix;
  String? locator;

  /// Obsolete Mic-E telemetry values.
  List<num>? legacyTelemetry;

  /// The destination address SSID: the generic digipeater path code.
  num? destinationSsid;

  MicEReport({
    super.latitude,
    super.longitude,
    super.ambiguity,
    super.symbol,
    super.compressed,
    super.compression,
    super.courseDegrees,
    super.speedKnots,
    super.altitudeFeet,
    super.phg,
    super.rangeMiles,
    super.dfs,
    super.area,
    super.dfBearing,
    super.storm,
    super.dao,
    super.telemetry,
    super.frequency,
    super.weather,
    super.signpost,
    super.comment,
    this.micEMessage = 'off-duty',
    this.oldData = false,
    this.altitudeInComment = false,
    this.typeCode,
    this.deviceSuffix,
    this.locator,
    this.legacyTelemetry,
    this.destinationSsid,
  });

  @override
  String get type => 'mic-e';
}

/// An object report (`;`).
class ObjectReport extends PositionedData {
  /// The object's name, 1-9 characters.
  String name;
  bool killed;
  AprsTimestamp? timestamp;

  ObjectReport({
    super.latitude,
    super.longitude,
    super.ambiguity,
    super.symbol,
    super.compressed,
    super.compression,
    super.courseDegrees,
    super.speedKnots,
    super.altitudeFeet,
    super.phg,
    super.rangeMiles,
    super.dfs,
    super.area,
    super.dfBearing,
    super.storm,
    super.dao,
    super.telemetry,
    super.frequency,
    super.weather,
    super.signpost,
    super.comment,
    this.name = '',
    this.killed = false,
    this.timestamp,
  });

  @override
  String get type => 'object';
}

/// An item report (`)`).
class ItemReport extends PositionedData {
  /// The item's name, 3-9 characters.
  String name;
  bool killed;

  ItemReport({
    super.latitude,
    super.longitude,
    super.ambiguity,
    super.symbol,
    super.compressed,
    super.compression,
    super.courseDegrees,
    super.speedKnots,
    super.altitudeFeet,
    super.phg,
    super.rangeMiles,
    super.dfs,
    super.area,
    super.dfBearing,
    super.storm,
    super.dao,
    super.telemetry,
    super.frequency,
    super.weather,
    super.signpost,
    super.comment,
    this.name = '',
    this.killed = false,
  });

  @override
  String get type => 'item';
}

/// A message (`:`).
class Message extends AprsData {
  String addressee;
  String text;
  String? messageId;

  /// A reply-ack; the empty string says the sender is reply-ack capable with nothing to ack.
  String? replyAck;

  Message({this.addressee = '', this.text = '', this.messageId, this.replyAck});

  @override
  String get type => 'message';
}

/// A message acknowledgement.
class Ack extends AprsData {
  String addressee;
  String ackedId;
  String? messageId;
  String? replyAck;

  Ack({this.addressee = '', this.ackedId = '', this.messageId, this.replyAck});

  @override
  String get type => 'ack';
}

/// A message rejection.
class Reject extends AprsData {
  String addressee;
  String rejectedId;
  String? messageId;
  String? replyAck;

  Reject({this.addressee = '', this.rejectedId = '', this.messageId, this.replyAck});

  @override
  String get type => 'reject';
}

/// A bulletin or announcement (addressee `BLN...`).
class Bulletin extends AprsData {
  String addressee;
  String text;
  String? messageId;

  Bulletin({this.addressee = '', this.text = '', this.messageId});

  @override
  String get type => 'bulletin';
}

/// A National Weather Service bulletin (addressee `NWS-...` and similar).
class NwsBulletin extends AprsData {
  String addressee;
  String text;
  String? messageId;

  NwsBulletin({this.addressee = '', this.text = '', this.messageId});

  @override
  String get type => 'nws-bulletin';
}

/// Telemetry channel names (`PARM.`).
class TelemetryNames extends AprsData {
  String addressee;
  List<String> names;
  String? messageId;

  TelemetryNames({this.addressee = '', List<String>? names, this.messageId}) : names = names ?? [];

  @override
  String get type => 'telemetry-names';
}

/// Telemetry units and labels (`UNIT.`).
class TelemetryUnits extends AprsData {
  String addressee;
  List<String> units;
  String? messageId;

  TelemetryUnits({this.addressee = '', List<String>? units, this.messageId}) : units = units ?? [];

  @override
  String get type => 'telemetry-units';
}

/// Telemetry equation coefficients (`EQNS.`).
class TelemetryCoefficients extends AprsData {
  String addressee;
  List<num> coefficients;

  /// The coefficients as sent (`.53`), so they can be written back the same.
  List<String>? coefficientsText;
  String? messageId;

  TelemetryCoefficients({this.addressee = '', List<num>? coefficients, this.coefficientsText, this.messageId})
      : coefficients = coefficients ?? [];

  @override
  String get type => 'telemetry-coefficients';
}

/// Telemetry bit sense and project title (`BITS.`).
class TelemetryBits extends AprsData {
  String addressee;

  /// Eight `0`/`1` characters, B1 first.
  String bits;
  String? project;
  String? messageId;

  TelemetryBits({this.addressee = '', this.bits = '', this.project, this.messageId});

  @override
  String get type => 'telemetry-bits';
}

/// A directed query (`?APRSx` in a message).
class DirectedQuery extends AprsData {
  String addressee;
  String queryType;
  String? target;

  DirectedQuery({this.addressee = '', this.queryType = '', this.target});

  @override
  String get type => 'directed-query';
}

/// Meteor scatter beam heading and power codes (`^B7`).
class BeamHeading {
  String headingCode;
  String powerCode;

  BeamHeading({this.headingCode = '', this.powerCode = ''});
}

/// A status report (`>`).
class StatusReport extends AprsData {
  AprsTimestamp? timestamp;
  String? locator;
  AprsSymbol? symbol;
  BeamHeading? beam;
  String? text;

  StatusReport({this.timestamp, this.locator, this.symbol, this.beam, this.text});

  @override
  String get type => 'status';
}

/// A telemetry report (`T#`).
class TelemetryReport extends AprsData {
  /// The sequence as sent.
  String? sequence;

  /// Analog values; `null` for an empty one.
  List<num?> analog;

  /// The analog values as sent (`073`, `190.0`), so they can be written back the same.
  List<String?>? analogText;

  /// Eight `0`/`1` characters, B1 first.
  String? bits;
  String? comment;

  TelemetryReport({this.sequence, List<num?>? analog, this.analogText, this.bits, this.comment})
      : analog = analog ?? [];

  @override
  String get type => 'telemetry';
}

/// A positionless weather report (`_`).
class WeatherReport extends AprsData {
  AprsTimestamp? timestamp;
  Weather weather;
  String? comment;

  WeatherReport({this.timestamp, Weather? weather, this.comment}) : weather = weather ?? Weather();

  @override
  String get type => 'weather';
}

/// Raw weather station data (`#`, `*`, `$ULTW`, `!!`), kept as text.
class RawWeather extends AprsData {
  /// peet-bros-hash, peet-bros-star, ultimeter-packet, ultimeter-logging.
  String format;
  String? data;

  RawWeather({this.format = 'peet-bros-hash', this.data});

  @override
  String get type => 'raw-weather';
}

/// A raw NMEA sentence (`$`).
class NmeaSentence extends AprsData {
  /// The sentence without the `$`, up to and including any `*hh` checksum.
  String sentence;
  bool hasChecksum;
  num? latitude;
  num? longitude;

  /// `valid` or `invalid`.
  String? fix;
  num? courseDegrees;
  num? speedKnots;
  num? altitudeM;

  /// `HH:MM:SS`, with any fraction of a second as sent.
  String? time;
  String? waypoint;

  /// Text after the checksum (TinyTrack and FreeTrak send one), as sent.
  String? comment;

  NmeaSentence({
    this.sentence = '',
    this.hasChecksum = false,
    this.latitude,
    this.longitude,
    this.fix,
    this.courseDegrees,
    this.speedKnots,
    this.altitudeM,
    this.time,
    this.waypoint,
    this.comment,
  });

  @override
  String get type => 'nmea';
}

/// A Maidenhead locator beacon (`[`), obsolete.
class MaidenheadBeacon extends AprsData {
  String locator;
  String? comment;

  MaidenheadBeacon({this.locator = '', this.comment});

  @override
  String get type => 'maidenhead-beacon';
}

/// A general query's footprint: a latitude, a longitude and a radius (APRS12c ch. 15).
class QueryFootprint {
  /// Degrees, north positive.
  num latitude;

  /// Degrees, east positive.
  num longitude;
  num radiusMiles;

  /// The latitude as sent (` 34.0`, `-.1715`), with any leading space, so it can be written back the same.
  String? latitudeText;

  /// The longitude as sent, so it can be written back the same.
  String? longitudeText;

  QueryFootprint({
    this.latitude = 0,
    this.longitude = 0,
    this.radiusMiles = 0,
    this.latitudeText,
    this.longitudeText,
  });
}

/// A general query (`?`).
class Query extends AprsData {
  String queryType;
  QueryFootprint? footprint;

  Query({this.queryType = '', this.footprint});

  @override
  String get type => 'query';
}

/// Station capabilities (`<`). Each capability is `[token]` or `[token, value]`.
class Capabilities extends AprsData {
  List<List<String>> capabilities;

  Capabilities({List<List<String>>? capabilities}) : capabilities = capabilities ?? [];

  @override
  String get type => 'capabilities';
}

/// Third-party traffic (`}`): a packet from another network.
class ThirdParty extends AprsData {
  AprsPacket packet;

  ThirdParty(this.packet);

  @override
  String get type => 'third-party';
}

/// User-defined data (`{`).
class UserDefined extends AprsData {
  String userId;
  String packetType;

  /// The data, one character per byte (U+0000-U+00FF).
  String? data;

  UserDefined({this.userId = '', this.packetType = '', this.data});

  @override
  String get type => 'user-defined';
}

/// Invalid or test data (`,`).
class TestData extends AprsData {
  String? data;

  TestData({this.data});

  @override
  String get type => 'test';
}

/// An Agrelo DFJr / MicroFinder report (`%`).
class AgreloDf extends AprsData {
  num bearingDegrees;
  num quality;

  AgreloDf({this.bearingDegrees = 0, this.quality = 0});

  @override
  String get type => 'agrelo-df';
}

/// Data that was not decoded; the diagnostics say why.
class Unrecognized extends AprsData {
  /// `empty`, `not-aprs`, `reserved-data-type` or `malformed`.
  String reason;

  Unrecognized([this.reason = 'malformed']);

  @override
  String get type => 'unrecognized';

  @override
  bool operator ==(Object other) => other is Unrecognized && other.reason == reason;

  @override
  int get hashCode => reason.hashCode;
}

/// A digipeater path entry.
class PathEntry {
  /// The address, e.g. `WIDE2-1` or `qAR`.
  String address;

  /// Marked used (`*`), or implied used by a later used entry.
  bool used;

  PathEntry(this.address, [this.used = false]);

  @override
  String toString() => used ? '$address*' : address;
}

/// An APRS-IS q-construct and the station it names (the IGate).
class QConstruct {
  /// e.g. `qAR`.
  String construct;
  String? station;

  QConstruct(this.construct, [this.station]);
}

/// A device from the APRS device identification database.
class DeviceInfo {
  String? vendor;
  String? model;
  String? className;
  String? os;
  List<String>? features;

  DeviceInfo({this.vendor, this.model, this.className, this.os, this.features});

  @override
  String toString() {
    final v = vendor;
    final m = model;
    if (v != null && m != null) return '$v $m';
    if (v != null) return v;
    if (m != null) return m;
    return '';
  }
}

/// A decoded APRS packet.
class AprsPacket {
  String source;
  String destination;
  List<PathEntry> path;
  Uint8List information;
  AprsData data;
  List<Diagnostic> diagnostics;

  /// The APRS-IS q-construct in the path, if any.
  QConstruct? qConstruct;

  /// The sending device, from the device identification database.
  DeviceInfo? device;

  /// Whether this packet was carried inside a third-party packet.
  bool thirdParty;

  AprsPacket({
    required this.source,
    required this.destination,
    List<PathEntry>? path,
    required this.information,
    required this.data,
    List<Diagnostic>? diagnostics,
    this.qConstruct,
    this.device,
    this.thirdParty = false,
  })  : path = path ?? [],
        diagnostics = diagnostics ?? [];
}
