// What a program does with a packet it received: ask about its diagnostics, write it out again as
// received, and read the values behind a PHG's codes.

import 'dart:math' as math;
import 'dart:typed_data';

import 'encode/index.dart';
import 'encode/shape.dart';
import 'types.dart';

/// Whether decoding the packet found an error.
bool hasErrors(AprsPacket packet) => packet.diagnostics.any((d) => d.severity == 'error');

/// Whether decoding the packet found a warning.
bool hasWarnings(AprsPacket packet) => packet.diagnostics.any((d) => d.severity == 'warning');

/// A received packet as the bytes of a TNC2 / APRS-IS line: its header, then the information
/// field exactly as received. The header written is read back.
Uint8List packetToTnc2Bytes(AprsPacket packet) {
  return guarded(() {
    checkReadsAsHeld(packet.information, packet.destination, packet.data);
    return tnc2BytesOf(packet.source, packet.destination, packet.path, packet.information);
  });
}

/// A received packet as a TNC2 / APRS-IS line of text.
String packetToTnc2(AprsPacket packet) => tnc2TextOf(packetToTnc2Bytes(packet));

/// A received packet as an AX.25 UI frame (no flags, no FCS), the information field as received.
Uint8List packetToAx25(AprsPacket packet) {
  return guarded(() {
    checkReadsAsHeld(packet.information, packet.destination, packet.data);
    return ax25Of(packet.source, packet.destination, packet.path, packet.information);
  });
}

/// What a PHG's codes stand for.
class PhgValues {
  final num powerWatts;
  final num heightFeet;
  final num gainDb;

  /// Degrees of the beam's centre; `null` for omnidirectional.
  final num? directivityDegrees;

  const PhgValues({
    required this.powerWatts,
    required this.heightFeet,
    required this.gainDb,
    required this.directivityDegrees,
  });
}

/// The power, height, gain and directivity a PHG's codes stand for (APRS12c ch. 7).
PhgValues phgValues(Phg phg) {
  return PhgValues(
    powerWatts: phg.power.toDouble() * phg.power.toDouble(),
    heightFeet: 10.0 * math.pow(2.0, phg.height.toDouble()),
    gainDb: phg.gain,
    directivityDegrees: phg.directivity == 0 ? null : phg.directivity.toDouble() * 45,
  );
}
