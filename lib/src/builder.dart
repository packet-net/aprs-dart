// A fluent builder for the packets an application typically sends.
//
// `build()` encodes the packet, so anything the spec does not allow is refused there, with an
// `AprsEncodeError` that says why.

import 'dart:typed_data';

import 'encode/common.dart'
    show DEFAULT_DESTINATION, firstRefusal, markEmptyMessageId, markGivenTwice, nearest, numberFault, refuse;
import 'errors.dart' show AprsEncodeError;
import 'encode/index.dart'
    show
        EncodedInformation,
        WriteOptions,
        ax25Of,
        checkHeaderAddresses,
        encodeInformationWith,
        tnc2BytesOf,
        tnc2TextOf,
        wrapKiss;
import 'symbols.dart';
import 'types.dart';

export 'encode/common.dart' show DEFAULT_DESTINATION;

/// A packet the builder made: its parts, and the ways to send it.
class BuiltPacket {
  final String source;

  /// The destination (for Mic-E, the one the encoder computed).
  final String destination;
  final List<PathEntry> path;
  final AprsData data;

  /// A copy of the information field bytes: changing it changes nothing the packet writes.
  final Uint8List information;
  final Uint8List _information;

  BuiltPacket({
    required this.source,
    required this.destination,
    required List<PathEntry> path,
    required this.data,
    required Uint8List information,
  })  : path = List<PathEntry>.unmodifiable([for (final e in path) PathEntry(e.address, e.used)]),
        information = Uint8List.fromList(information),
        _information = Uint8List.fromList(information);

  /// The TNC2 / APRS-IS line.
  String toTnc2() => tnc2TextOf(toTnc2Bytes());

  /// The TNC2 / APRS-IS line as bytes.
  Uint8List toTnc2Bytes() => tnc2BytesOf(source, destination, path, _information);

  /// The AX.25 UI frame (no flags, no FCS).
  Uint8List toAx25() => ax25Of(source, destination, path, _information);

  /// The AX.25 frame wrapped for a KISS TNC.
  Uint8List toKiss([num port = 0]) => wrapKiss(toAx25(), port);
}

class _Header {
  final String source;
  final String? destination;
  final List<PathEntry> path;

  _Header({required this.source, this.destination, required List<PathEntry> path}) : path = List<PathEntry>.of(path);
}

PathEntry _pathEntryOf(Object entry) {
  if (entry is PathEntry) return PathEntry(entry.address, entry.used);
  if (entry is String) {
    return entry.endsWith('*') ? PathEntry(entry.substring(0, entry.length - 1), true) : PathEntry(entry, false);
  }
  throw ArgumentError('a path entry is an address or a PathEntry');
}

/// Judges the header given, encodes the data and keeps the information field, so a BuiltPacket
/// can be written.
BuiltPacket _built(_Header header, AprsData Function() makeData, [bool micE = false]) {
  final path = [for (final e in header.path) PathEntry(e.address, e.used)];
  final given = micE ? DEFAULT_DESTINATION : (header.destination ?? DEFAULT_DESTINATION);
  checkHeaderAddresses(header.source, given, path);
  final data = makeData();
  final encoded = _encodeChecked(data, micE ? WriteOptions(micEBytesFirst: true) : WriteOptions());
  final destination = encoded.destination ?? header.destination ?? DEFAULT_DESTINATION;
  checkHeaderAddresses(header.source, destination, path);
  final information = Uint8List.fromList(encoded.information);
  return BuiltPacket(
    source: header.source,
    destination: destination,
    path: path,
    data: data,
    information: information,
  );
}

/// Weather as a program may have it: the units APRS sends (Fahrenheit, inches), or Celsius and
/// millimetres, which the builder converts. Give each value in one unit; a value in two units is
/// refused when the packet is built.
class WeatherInput {
  num? windDirectionDegrees;
  num? windSpeedMph;
  num? windGustMph;
  num? temperatureF;
  num? temperatureC;
  num? rain1hIn;
  num? rain1hMm;
  num? rain24hIn;
  num? rain24hMm;
  num? rainMidnightIn;
  num? rainMidnightMm;
  num? rainRaw;
  num? humidityPercent;
  num? pressureMbar;
  num? luminosityWM2;
  num? snow24hIn;
  String? software;
  String? unit;
  List<ExtraWeatherField>? extra;

  WeatherInput({
    this.windDirectionDegrees,
    this.windSpeedMph,
    this.windGustMph,
    this.temperatureF,
    this.temperatureC,
    this.rain1hIn,
    this.rain1hMm,
    this.rain24hIn,
    this.rain24hMm,
    this.rainMidnightIn,
    this.rainMidnightMm,
    this.rainRaw,
    this.humidityPercent,
    this.pressureMbar,
    this.luminosityWM2,
    this.snow24hIn,
    this.software,
    this.unit,
    this.extra,
  });

  /// The same weather read from Weather data.
  factory WeatherInput.fromWeather(Weather w) => WeatherInput(
        windDirectionDegrees: w.windDirectionDegrees,
        windSpeedMph: w.windSpeedMph,
        windGustMph: w.windGustMph,
        temperatureF: w.temperatureF,
        rain1hIn: w.rain1hIn,
        rain24hIn: w.rain24hIn,
        rainMidnightIn: w.rainMidnightIn,
        rainRaw: w.rainRaw,
        humidityPercent: w.humidityPercent,
        pressureMbar: w.pressureMbar,
        luminosityWM2: w.luminosityWM2,
        snow24hIn: w.snow24hIn,
        software: w.software,
        unit: w.unit,
        extra: w.extra,
      );
}

const double _mmPerInch = 25.4;

/// For weather given a value in two units, the weather with the APRS-unit values instead.
final Expando<Weather> _aprsUnits = Expando<Weather>('aprsUnits');

Weather _copyWeather(Weather w) => Weather(
      windDirectionDegrees: w.windDirectionDegrees,
      windSpeedMph: w.windSpeedMph,
      windGustMph: w.windGustMph,
      temperatureF: w.temperatureF,
      rain1hIn: w.rain1hIn,
      rain24hIn: w.rain24hIn,
      rainMidnightIn: w.rainMidnightIn,
      rainRaw: w.rainRaw,
      humidityPercent: w.humidityPercent,
      pressureMbar: w.pressureMbar,
      luminosityWM2: w.luminosityWM2,
      snow24hIn: w.snow24hIn,
      software: w.software,
      unit: w.unit,
      extra: w.extra,
    );

/// Weather in the units APRS sends; a value in two units is refused.
Weather _weatherOf(Object input) {
  if (input is Weather) return _copyWeather(input);
  if (input is! WeatherInput) throw ArgumentError('weather is a WeatherInput or Weather');
  final w = Weather(
    windDirectionDegrees: input.windDirectionDegrees,
    windSpeedMph: input.windSpeedMph,
    windGustMph: input.windGustMph,
    temperatureF: input.temperatureF,
    rain1hIn: input.rain1hIn,
    rain24hIn: input.rain24hIn,
    rainMidnightIn: input.rainMidnightIn,
    rainRaw: input.rainRaw,
    humidityPercent: input.humidityPercent,
    pressureMbar: input.pressureMbar,
    luminosityWM2: input.luminosityWM2,
    snow24hIn: input.snow24hIn,
    software: input.software,
    unit: input.unit,
    extra: input.extra,
  );
  final other = Weather(
    windDirectionDegrees: input.windDirectionDegrees,
    windSpeedMph: input.windSpeedMph,
    windGustMph: input.windGustMph,
    temperatureF: input.temperatureF,
    rain1hIn: input.rain1hIn,
    rain24hIn: input.rain24hIn,
    rainMidnightIn: input.rainMidnightIn,
    rainRaw: input.rainRaw,
    humidityPercent: input.humidityPercent,
    pressureMbar: input.pressureMbar,
    luminosityWM2: input.luminosityWM2,
    snow24hIn: input.snow24hIn,
    software: input.software,
    unit: input.unit,
    extra: input.extra,
  );
  String? twice;
  if (input.temperatureC != null) {
    if (w.temperatureF != null) twice = 'weather temperatureF is given in two units';
    w.temperatureF = input.temperatureC! * 9 / 5 + 32;
  }
  if (input.rain1hMm != null) {
    if (w.rain1hIn != null) twice = 'weather rain1hIn is given in two units';
    w.rain1hIn = input.rain1hMm! / _mmPerInch;
  }
  if (input.rain24hMm != null) {
    if (w.rain24hIn != null) twice = 'weather rain24hIn is given in two units';
    w.rain24hIn = input.rain24hMm! / _mmPerInch;
  }
  if (input.rainMidnightMm != null) {
    if (w.rainMidnightIn != null) twice = 'weather rainMidnightIn is given in two units';
    w.rainMidnightIn = input.rainMidnightMm! / _mmPerInch;
  }
  if (twice == null) return w;
  markGivenTwice(w, twice);
  w.givenTwiceReason = twice;
  _aprsUnits[w] = other;
  return w;
}

Weather? _weatherIn(AprsData data) {
  if (data is PositionedFields) return data.weather;
  if (data is WeatherReport) return data.weather;
  return null;
}

AprsData _withWeather(AprsData data, Weather weather) {
  AprsData copy;
  if (data is PositionReport) {
    final c = PositionReport()
      ..copyPositionedFrom(data)
      ..timestamp = data.timestamp
      ..messaging = data.messaging;
    c.weather = weather;
    copy = c;
  } else if (data is ObjectReport) {
    final c = ObjectReport(name: data.name)
      ..copyPositionedFrom(data)
      ..timestamp = data.timestamp
      ..killed = data.killed;
    c.weather = weather;
    copy = c;
  } else if (data is ItemReport) {
    final c = ItemReport(name: data.name)
      ..copyPositionedFrom(data)
      ..killed = data.killed;
    c.weather = weather;
    copy = c;
  } else if (data is MicEReport) {
    final c = MicEReport(
      micEMessage: data.micEMessage,
      oldData: data.oldData,
      altitudeInComment: data.altitudeInComment,
      typeCode: data.typeCode,
      deviceSuffix: data.deviceSuffix,
      locator: data.locator,
      legacyTelemetry: data.legacyTelemetry,
      destinationSsid: data.destinationSsid,
    )..copyPositionedFrom(data);
    c.weather = weather;
    copy = c;
  } else if (data is WeatherReport) {
    copy = WeatherReport(timestamp: data.timestamp, weather: weather, comment: data.comment);
  } else {
    return data;
  }
  copy.givenTwiceReason = data.givenTwiceReason;
  copy.emptyMessageId = data.emptyMessageId;
  copy.shapeFaults = [...data.shapeFaults];
  copy.strayFields = {...data.strayFields};
  return copy;
}

/// Encodes data a builder made from one input that gave a value in two units: every value is
/// checked on its own, so the refusal is the first code in the order among both encodings and
/// `value-given-twice`. Other data is encoded as it is.
EncodedInformation _encodeChecked(AprsData data, WriteOptions options) {
  final weather = _weatherIn(data);
  final other = weather == null ? null : _aprsUnits[weather];
  if (other == null) return encodeInformationWith(data, options);
  final faults = <AprsEncodeError>[];
  for (final d in [data, _withWeather(data, other)]) {
    try {
      encodeInformationWith(d, options);
    } on AprsEncodeError catch (e) {
      faults.add(e);
    }
  }
  faults.add(AprsEncodeError('a weather value is given in two units', 'value-given-twice'));
  throw firstRefusal(faults);
}

AprsSymbol _asSymbol(Object symbol) {
  if (symbol is String) return symbolOf(symbol);
  if (symbol is AprsSymbol) return symbol;
  throw ArgumentError('a symbol is an AprsSymbol or two characters');
}

/// A timestamp from a DateTime, in UTC: day, hour and minute (`dhm-zulu`, the recommended form),
/// or hours, minutes and seconds (`hms`).
AprsTimestamp timestampOf(DateTime date, [String kind = 'dhm-zulu']) {
  final utc = date.toUtc();
  return kind == 'hms'
      ? AprsTimestamp('hms', hour: utc.hour, minute: utc.minute, second: utc.second)
      : AprsTimestamp('dhm-zulu', day: utc.day, hour: utc.hour, minute: utc.minute);
}

AprsTimestamp _asTimestamp(Object t, [String? kind]) {
  if (t is DateTime) return timestampOf(t, kind ?? 'dhm-zulu');
  if (t is AprsTimestamp) return t;
  throw ArgumentError('a timestamp is a DateTime or an AprsTimestamp');
}

/// Starts a packet: `Aprs.from('M0LTE-9')`.
class Aprs {
  /// A packet from [source].
  static PacketBuilder from(String source) => PacketBuilder._(_Header(source: source, path: []));
}

/// The header, then the kind of packet.
class PacketBuilder {
  final _Header _header;

  PacketBuilder._(this._header);

  /// The destination (tocall) identifying the sending software; ignored for Mic-E.
  PacketBuilder to(String destination) =>
      PacketBuilder._(_Header(source: _header.source, destination: destination, path: _header.path));

  /// The digipeater path, e.g. `via(['WIDE1-1', 'WIDE2-1'])`; a trailing `*` marks an entry used.
  PacketBuilder via(List<Object> path) => viaAll(path);

  /// The digipeater path from any iterable of addresses or PathEntry values.
  PacketBuilder viaAll(Iterable<Object> path) => PacketBuilder._(_Header(
      source: _header.source, destination: _header.destination, path: [..._header.path, ...path.map(_pathEntryOf)]));

  /// A position report.
  PositionBuilder position(num latitude, num longitude) => PositionBuilder._(_header, latitude, longitude);

  /// A weather report with a position: the weather station symbol, unless another is picked.
  PositionBuilder weatherAt(Object weather, num latitude, num longitude, {DateTime? at}) {
    final b = PositionBuilder._(_header, latitude, longitude).symbol('/_').weather(weather);
    return at == null ? b : b.timestamp(at);
  }

  /// A positionless weather report; `at` is the report's time, needed by the encoder.
  DataBuilder weather(Object weather, {DateTime? at}) {
    return DataBuilder._(_header, () {
      final data = WeatherReport(weather: _weatherOf(weather));
      if (at != null) {
        final utc = at.toUtc();
        data.timestamp = AprsTimestamp('mdhm', month: utc.month, day: utc.day, hour: utc.hour, minute: utc.minute);
      }
      return data;
    });
  }

  /// An object. Objects always carry a timestamp: give one with `timestamp(...)`.
  ObjectBuilder object(String name, num latitude, num longitude) => ObjectBuilder._(_header, name, latitude, longitude);

  /// An item.
  ItemBuilder item(String name, num latitude, num longitude) => ItemBuilder._(_header, name, latitude, longitude);

  /// A Mic-E report: its position and message type go in the destination address.
  MicEBuilder micE(num latitude, num longitude) => MicEBuilder._(_header, latitude, longitude);

  /// A message to [addressee].
  MessageBuilder message(String addressee, [String text = '']) => MessageBuilder._(_header, addressee, text);

  /// An acknowledgement of message [id] from [addressee].
  DataBuilder ack(String addressee, String id) => DataBuilder._(_header, Ack(addressee: addressee, ackedId: id));

  /// A rejection of message [id] from [addressee].
  DataBuilder reject(String addressee, String id) =>
      DataBuilder._(_header, Reject(addressee: addressee, rejectedId: id));

  /// A bulletin (`id` a digit) or announcement (`id` a letter), optionally to a group.
  DataBuilder bulletin(String id, [String text = '', String group = '']) =>
      DataBuilder._(_header, Bulletin(addressee: 'BLN$id$group', text: text));

  /// A status report.
  StatusBuilder status([String? text]) => StatusBuilder._(_header, text);

  /// A telemetry report: sequence, five analog values and eight bits.
  TelemetryBuilder telemetry([num? sequence, List<num?>? analog, String bits = '00000000']) =>
      TelemetryBuilder._(_header, sequence, analog ?? const <num?>[null, null, null, null, null], bits);

  /// Telemetry channel names (`PARM.`), sent to the station whose telemetry they describe.
  DataBuilder telemetryNames(List<String> names, [String? addressee]) =>
      DataBuilder._(_header, TelemetryNames(addressee: addressee ?? _header.source, names: [...names]));

  /// Telemetry units and labels (`UNIT.`).
  DataBuilder telemetryUnits(List<String> units, [String? addressee]) =>
      DataBuilder._(_header, TelemetryUnits(addressee: addressee ?? _header.source, units: [...units]));

  /// Telemetry equation coefficients (`EQNS.`): a, b, c for each analog channel.
  DataBuilder telemetryCoefficients(List<num> coefficients, [String? addressee]) => DataBuilder._(
      _header, TelemetryCoefficients(addressee: addressee ?? _header.source, coefficients: [...coefficients]));

  /// Telemetry bit sense and project title (`BITS.`).
  DataBuilder telemetryBits(String bits, [String? project, String? addressee]) =>
      DataBuilder._(_header, TelemetryBits(addressee: addressee ?? _header.source, bits: bits, project: project));

  /// Any data, built by hand.
  DataBuilder data(AprsData data) => DataBuilder._(_header, data);
}

/// Builds data that needs nothing more.
class DataBuilder {
  final _Header _header;
  final Object _value;

  DataBuilder._(this._header, this._value);

  AprsData _makeData() {
    final v = _value;
    if (v is AprsData) return v;
    return (v as AprsData Function())();
  }

  /// Encodes the packet; throws AprsEncodeError if the spec does not allow it.
  BuiltPacket build() => _built(_header, _makeData);

  /// Shorthand for `build().toTnc2()`.
  String toTnc2() => build().toTnc2();
}

/// What positions, objects, items and Mic-E reports share.
abstract class PositionedBuilder<Self> {
  final _Header _header;
  final PositionedFields _fields;
  String? _altitudeUnit;

  PositionedBuilder._(this._header, num latitude, num longitude)
      : _fields = PositionedFields(latitude: latitude, longitude: longitude);

  Self _self();

  /// The unit the altitude was last given in.
  String? get altitudeUnit => _altitudeUnit;

  /// The display symbol: `Symbols.car`, or its two characters (`'/>'`).
  Self symbol(Object symbol) {
    _fields.symbol = _asSymbol(symbol);
    return _self();
  }

  /// Course over the ground, degrees: 360 is north and 0 is unknown.
  Self courseDegrees(num degrees) {
    _fields.courseDegrees = degrees;
    return _self();
  }

  /// Speed, knots.
  Self speedKnots(num knots) {
    _fields.speedKnots = knots;
    return _self();
  }

  /// Speed, km/h (sent in knots, 1.852 km/h each, rounded once to the knot).
  Self speedKmh(num kmh) {
    _fields.speedKnots = kmh / 1.852;
    return _self();
  }

  /// Altitude, feet.
  Self altitudeFeet(num feet) {
    _fields.altitudeFeet = feet;
    _altitudeUnit = 'feet';
    return _self();
  }

  /// Altitude, metres: converted to feet for a `/A=`, or rounded to the metre for Mic-E.
  Self altitudeM(num metres) {
    _fields.altitudeFeet = metres / 0.3048;
    _altitudeUnit = 'metres';
    return _self();
  }

  /// Free text.
  Self comment(String text) {
    _fields.comment = text;
    return _self();
  }

  /// An APRS 1.2 voice frequency.
  Self frequency(num mhz, [VoiceFrequency? details]) {
    _fields.frequency = VoiceFrequency(
      mhz: mhz,
      tone: details?.tone,
      toneValue: details?.toneValue,
      offsetKhz: details?.offsetKhz,
      range: details?.range,
      rangeKm: details?.rangeKm ?? false,
      narrow: details?.narrow ?? false,
      tenKhzResolution: details?.tenKhzResolution ?? false,
    );
    return _self();
  }

  /// Base-91 comment telemetry: a sequence and one to five analog values (0-8280).
  Self telemetry(num sequence, List<num> analog, [num? digital]) {
    _fields.telemetry = CommentTelemetry(sequence: sequence, analog: [...analog], digital: digital);
    return _self();
  }

  /// A `!DAO!` for about a foot of precision (base-91), with its datum (`W` is WGS84).
  Self dao([String datum = 'W', String precision = 'base91']) {
    _fields.dao = Dao(datum: datum, precision: precision);
    return _self();
  }

  /// Blanks 1-4 digits of the position (APRS12c ch. 6).
  Self ambiguity(num digits) {
    _fields.ambiguity = digits;
    return _self();
  }
}

/// A position (`!`, `=`, `/`, `@`), or an object or item's position.
abstract class ReportBuilder<Self> extends PositionedBuilder<Self> {
  ReportBuilder._(super.header, super.latitude, super.longitude) : super._();

  /// Power, antenna height, gain and directivity codes (APRS12c ch. 7).
  Self phg(num power, num height, num gain, [num directivity = 0, num? beaconsPerHour]) {
    _fields.phg = Phg(
      power: power,
      height: height,
      gain: gain,
      directivity: directivity,
      beaconsPerHour: beaconsPerHour,
    );
    return _self();
  }

  /// A pre-calculated radio range, miles.
  Self rangeMiles(num miles) {
    _fields.rangeMiles = miles;
    return _self();
  }

  Object? _weatherValue;

  /// Weather data (needs a weather station symbol, `_`).
  Self weather(Object weather) {
    _weatherValue = weather;
    return _self();
  }

  /// The compressed format (APRS12c ch. 9), with its type byte if you want to set it.
  Self compressed([CompressionType? compression]) {
    _fields.compressed = true;
    if (compression != null) _fields.compression = compression;
    return _self();
  }
}

/// A position report.
class PositionBuilder extends ReportBuilder<PositionBuilder> {
  AprsTimestamp? _timestampValue;
  bool _messagingValue = false;

  PositionBuilder._(super.header, super.latitude, super.longitude) : super._();

  @override
  PositionBuilder _self() => this;

  /// When the position was fixed: a DateTime (UTC) or a timestamp.
  PositionBuilder timestamp(Object at, [String? kind]) {
    _timestampValue = _asTimestamp(at, kind);
    return this;
  }

  /// The sender can receive APRS messages.
  PositionBuilder messaging([bool capable = true]) {
    _messagingValue = capable;
    return this;
  }

  BuiltPacket build() {
    return _built(_header, () {
      final data = PositionReport()
        ..copyPositionedFrom(_fields)
        ..timestamp = _timestampValue
        ..messaging = _messagingValue;
      if (_weatherValue != null) data.weather = _weatherOf(_weatherValue!);
      return data;
    });
  }

  String toTnc2() => build().toTnc2();
}

/// An object report.
class ObjectBuilder extends ReportBuilder<ObjectBuilder> {
  final String _name;
  AprsTimestamp? _timestampValue;
  bool _killedValue = false;

  ObjectBuilder._(_Header header, this._name, num latitude, num longitude) : super._(header, latitude, longitude);

  @override
  ObjectBuilder _self() => this;

  /// When the object was at this position (an object needs one).
  ObjectBuilder timestamp(Object at, [String? kind]) {
    _timestampValue = _asTimestamp(at, kind);
    return this;
  }

  /// Kills the object: receivers remove it.
  ObjectBuilder killed([bool killed = true]) {
    _killedValue = killed;
    return this;
  }

  BuiltPacket build() {
    return _built(_header, () {
      final data = ObjectReport(name: _name)
        ..copyPositionedFrom(_fields)
        ..timestamp = _timestampValue
        ..killed = _killedValue;
      if (_weatherValue != null) data.weather = _weatherOf(_weatherValue!);
      return data;
    });
  }

  String toTnc2() => build().toTnc2();
}

/// An item report.
class ItemBuilder extends ReportBuilder<ItemBuilder> {
  final String _name;
  bool _killedValue = false;

  ItemBuilder._(_Header header, this._name, num latitude, num longitude) : super._(header, latitude, longitude);

  @override
  ItemBuilder _self() => this;

  /// Kills the item: receivers remove it.
  ItemBuilder killed([bool killed = true]) {
    _killedValue = killed;
    return this;
  }

  BuiltPacket build() {
    return _built(_header, () {
      final data = ItemReport(name: _name)
        ..copyPositionedFrom(_fields)
        ..killed = _killedValue;
      if (_weatherValue != null) data.weather = _weatherOf(_weatherValue!);
      return data;
    });
  }

  String toTnc2() => build().toTnc2();
}

/// A Mic-E report.
class MicEBuilder extends PositionedBuilder<MicEBuilder> {
  String _messageValue = 'off-duty';
  String? _typeCodeValue = "'";
  String? _deviceSuffixValue;
  String? _locatorValue;
  bool _oldValue = false;

  MicEBuilder._(super.header, super.latitude, super.longitude) : super._();

  @override
  MicEBuilder _self() => this;

  /// The Mic-E message: `off-duty` (the default), `en-route`, `in-service`, `returning`, ...
  MicEBuilder micEMessage(String message) {
    _messageValue = message;
    return this;
  }

  /// Whether the sender can receive messages: the `` ` `` (yes) or `'` (no, the default) type code.
  MicEBuilder messaging([bool capable = true]) {
    _typeCodeValue = capable ? '`' : "'";
    return this;
  }

  /// The device type: the type code before the status text and the device suffix at its end.
  MicEBuilder deviceType([String? typeCode, String? suffix]) {
    if (typeCode != null) _typeCodeValue = typeCode;
    _deviceSuffixValue = suffix;
    return this;
  }

  /// A Maidenhead locator in the status text.
  MicEBuilder locator(String locator) {
    _locatorValue = locator.toUpperCase();
    return this;
  }

  /// Marks the position as old (not current) GPS data.
  MicEBuilder oldData([bool oldData = true]) {
    _oldValue = oldData;
    return this;
  }

  BuiltPacket build() {
    return _built(
      _header,
      () {
        final data = MicEReport(micEMessage: _messageValue)
          ..copyPositionedFrom(_fields)
          ..oldData = _oldValue;
        final course = data.courseDegrees;
        if (course != null && course.isFinite && nearest(course) == 0) data.courseDegrees = null;
        if (_typeCodeValue != null) data.typeCode = _typeCodeValue;
        if (_deviceSuffixValue != null) data.deviceSuffix = _deviceSuffixValue;
        if (_locatorValue != null) data.locator = _locatorValue;
        return data;
      },
      true,
    );
  }

  String toTnc2() => build().toTnc2();
}

/// A message.
class MessageBuilder {
  final _Header _header;
  final String _addressee;
  final String _text;
  String? _idValue;
  String? _replyAckValue;

  MessageBuilder._(this._header, this._addressee, this._text);

  /// A message ID (1-5 letters or digits), so the addressee acknowledges it.
  MessageBuilder messageId(Object id) {
    _idValue = id is String ? id : (id is num ? _numberString(id) : id.toString());
    return this;
  }

  /// A reply-ack: the ID of the other station's message this also acknowledges; `''` for none.
  MessageBuilder replyAck([String id = '']) {
    _replyAckValue = id;
    return this;
  }

  BuiltPacket build() {
    return _built(_header, () {
      final data = Message(addressee: _addressee, text: _text);
      if (_idValue != null) data.messageId = _idValue;
      if (_replyAckValue != null) data.replyAck = _replyAckValue;
      // A builder's empty message ID is out of range, refused; neutral data's is no ID.
      if (_idValue == '') markEmptyMessageId(data);
      return data;
    });
  }

  String toTnc2() => build().toTnc2();
}

/// A status report.
class StatusBuilder {
  final _Header _header;
  final String? _text;
  AprsTimestamp? _timestampValue;
  String? _locatorValue;
  AprsSymbol? _symbolValue;
  BeamHeading? _beamValue;

  StatusBuilder._(this._header, this._text);

  /// When (UTC day, hour and minute). A status with a locator has no timestamp.
  StatusBuilder timestamp(Object at) {
    _timestampValue = _asTimestamp(at, 'dhm-zulu');
    return this;
  }

  /// A Maidenhead locator, in place of a timestamp, and optionally its symbol.
  StatusBuilder locator(String locator, [Object? symbol]) {
    _locatorValue = locator.toUpperCase();
    if (symbol != null) _symbolValue = _asSymbol(symbol);
    return this;
  }

  /// The symbol that goes with a locator.
  StatusBuilder symbol(Object symbol) {
    _symbolValue = _asSymbol(symbol);
    return this;
  }

  /// Meteor scatter beam heading and power codes (`^B7`).
  StatusBuilder beam(String headingCode, String powerCode) {
    _beamValue = BeamHeading(headingCode: headingCode, powerCode: powerCode);
    return this;
  }

  BuiltPacket build() {
    return _built(_header, () {
      final data = StatusReport();
      if (_timestampValue != null) data.timestamp = _timestampValue;
      if (_locatorValue != null) data.locator = _locatorValue;
      if (_symbolValue != null) data.symbol = _symbolValue;
      if (_beamValue != null) data.beam = _beamValue;
      if (_text != null && _text.isNotEmpty) data.text = _text;
      return data;
    });
  }

  String toTnc2() => build().toTnc2();
}

/// A telemetry report.
class TelemetryBuilder {
  final _Header _header;
  final num? _sequence;
  final List<num?> _analog;
  final String _bits;
  String? _commentValue;

  TelemetryBuilder._(this._header, this._sequence, List<num?> analog, this._bits) : _analog = List<num?>.of(analog);

  /// Free text after the bits.
  TelemetryBuilder comment(String text) {
    _commentValue = text;
    return this;
  }

  BuiltPacket build() {
    return _built(_header, () {
      final number = _sequence;
      String? sequenceText;
      if (number != null) {
        if (!_isInteger(number) || number < 0 || number > 999) {
          refuse(numberFault(number), 'telemetry sequence ${_numberString(number)} is not 0-999');
        }
        final whole = number is int ? number : number.toInt();
        sequenceText = whole.toString().padLeft(3, '0');
      }
      final data = TelemetryReport(
        analog: List<num?>.of(_analog),
        bits: _bits,
        sequence: sequenceText,
      );
      if (_commentValue != null && _commentValue!.isNotEmpty) data.comment = _commentValue;
      return data;
    });
  }

  String toTnc2() => build().toTnc2();
}

bool _isInteger(num n) {
  if (n is int) return true;
  final d = n as double;
  return d.isFinite && d.truncateToDouble() == d;
}

String _numberString(num n) {
  if (n is int) return n.toString();
  if (n.isFinite && n.truncateToDouble() == n) return n.toInt().toString();
  return n.toString();
}
