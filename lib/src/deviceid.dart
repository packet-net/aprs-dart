// Device identification from the APRS device identification database
// (https://github.com/aprsorg/aprs-deviceid): by destination (tocall), or for a Mic-E report by
// its type code and suffix.

import 'deviceid_data.dart';
import 'types.dart';

export 'deviceid_data.dart' show deviceClasses, deviceidSourceCommit, deviceidSourceDate, deviceidSourceRepository;

class _CompiledTocall {
  final RegExp regex;
  final int fixed;
  final int length;
  final DeviceEntry entry;
  _CompiledTocall(this.regex, this.fixed, this.length, this.entry);
}

List<_CompiledTocall>? _compiled;

List<_CompiledTocall> _compile() {
  final existing = _compiled;
  if (existing != null) return existing;
  final out = <_CompiledTocall>[];
  for (final t in tocallEntries) {
    final re = StringBuffer('^');
    var fixed = 0;
    for (final c in t.tocall.split('')) {
      if (c == '?') {
        re.write('.');
      } else if (c == '*') {
        re.write('.*');
      } else if (c == 'n') {
        re.write('[0-9]');
      } else {
        re.write(RegExp.escape(c));
        fixed++;
      }
    }
    re.write(r'$');
    out.add(_CompiledTocall(RegExp(re.toString()), fixed, t.tocall.length, t.device));
  }
  // Most specific first: more fixed characters, then longer patterns.
  out.sort((a, b) {
    final byFixed = b.fixed.compareTo(a.fixed);
    return byFixed != 0 ? byFixed : b.length.compareTo(a.length);
  });
  _compiled = out;
  return out;
}

final Map<String, DeviceEntry?> _tocallCache = {};
const int _tocallCacheLimit = 4096;

/// The device a destination address (tocall) identifies, e.g. `APDW18` is Dire Wolf. The lookup is
/// case-sensitive: the database lists tocalls in upper case and a destination is a callsign, so
/// `APNl02` matches nothing.
DeviceInfo? identifyTocall(String destination) {
  final call = destination.split('-')[0];
  if (_tocallCache.containsKey(call)) return _tocallCache[call]?.toInfo();
  DeviceEntry? found;
  for (final t in _compile()) {
    if (t.regex.hasMatch(call)) {
      found = t.entry;
      break;
    }
  }
  if (_tocallCache.length >= _tocallCacheLimit) _tocallCache.clear();
  _tocallCache[call] = found;
  return found?.toInfo();
}

/// The device suffix at the end of Mic-E status text, if the database knows one for this type
/// code: a two-character suffix after `` ` `` or `'`, a one-character Kenwood suffix after `>` or `]`.
String? findMicESuffix(String typeCode, String text) {
  if (typeCode == '`' || typeCode == "'") {
    for (final m in micEEntries) {
      if (text.endsWith(m.suffix)) return m.suffix;
    }
  } else if (typeCode == '>' || typeCode == ']') {
    for (final m in micELegacyEntries) {
      final suffix = m.suffix;
      if (m.prefix == typeCode && suffix != null && text.endsWith(suffix)) return suffix;
    }
  }
  return null;
}

/// The device a Mic-E type code and suffix identify.
DeviceInfo? identifyMicE(String? typeCode, String? suffix) {
  if (typeCode == null) return null;
  if (typeCode == '`' || typeCode == "'") {
    if (suffix == null) return null;
    for (final m in micEEntries) {
      if (m.suffix == suffix) return m.device.toInfo();
    }
    return null;
  }
  if (typeCode == '>' || typeCode == ']') {
    for (final m in micELegacyEntries) {
      if (m.prefix == typeCode && m.suffix == suffix) return m.device.toInfo();
    }
    return null;
  }
  return null;
}

/// The device a packet identifies: by its Mic-E type code and suffix, else by its destination.
DeviceInfo? identifyDevice(AprsData data, String destination) {
  return data is MicEReport ? identifyMicE(data.typeCode, data.deviceSuffix) : identifyTocall(destination);
}
