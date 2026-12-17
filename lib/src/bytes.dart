// Byte and text helpers. APRS parsing works on a "binary string", one character per byte
// (U+0000-U+00FF), so fixed-width fields line up with the bytes sent; text fields are then
// decoded from their bytes as UTF-8, or as Latin-1 when they are not valid UTF-8.

import 'dart:typed_data';

/// One character per byte.
String bytesToBinary(Uint8List bytes, [int start = 0, int? end]) {
  final stop = end ?? bytes.length;
  if (stop <= start) return '';
  return String.fromCharCodes(bytes.sublist(start, stop));
}

/// The bytes of a binary string (each character must be U+0000-U+00FF).
Uint8List binaryToBytes(String s) {
  final out = Uint8List(s.length);
  for (var i = 0; i < s.length; i++) {
    out[i] = s.codeUnitAt(i) & 0xff;
  }
  return out;
}

/// Whether a binary string is all ASCII.
bool isAscii(String s) {
  for (var i = 0; i < s.length; i++) {
    if (s.codeUnitAt(i) > 0x7f) return false;
  }
  return true;
}

/// Decodes a binary string as UTF-8; `null` if it is not valid UTF-8.
String? decodeUtf8Binary(String s) {
  final out = StringBuffer();
  var i = 0;
  final n = s.length;
  while (i < n) {
    final b0 = s.codeUnitAt(i);
    if (b0 < 0x80) {
      var j = i + 1;
      while (j < n && s.codeUnitAt(j) < 0x80) {
        j++;
      }
      out.write(s.substring(i, j));
      i = j;
      continue;
    }
    int cp;
    int need;
    int min;
    if (b0 >= 0xc2 && b0 <= 0xdf) {
      cp = b0 & 0x1f;
      need = 1;
      min = 0x80;
    } else if (b0 >= 0xe0 && b0 <= 0xef) {
      cp = b0 & 0x0f;
      need = 2;
      min = 0x800;
    } else if (b0 >= 0xf0 && b0 <= 0xf4) {
      cp = b0 & 0x07;
      need = 3;
      min = 0x10000;
    } else {
      return null;
    }
    if (i + need >= n) return null;
    for (var k = 1; k <= need; k++) {
      final b = s.codeUnitAt(i + k);
      if ((b & 0xc0) != 0x80) return null;
      cp = (cp << 6) | (b & 0x3f);
    }
    if (cp < min || cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff)) return null;
    out.writeCharCode(cp);
    i += need + 1;
  }
  return out.toString();
}

/// Decodes bytes as UTF-8; `null` if they are not valid UTF-8.
String? decodeUtf8(Uint8List bytes) => decodeUtf8Binary(bytesToBinary(bytes));

/// Encodes a string as UTF-8, as a binary string.
String encodeUtf8Binary(String text) {
  final out = StringBuffer();
  for (final cp in text.runes) {
    if (cp < 0x80) {
      out.writeCharCode(cp);
    } else if (cp < 0x800) {
      out.writeCharCode(0xc0 | (cp >> 6));
      out.writeCharCode(0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      out.writeCharCode(0xe0 | (cp >> 12));
      out.writeCharCode(0x80 | ((cp >> 6) & 0x3f));
      out.writeCharCode(0x80 | (cp & 0x3f));
    } else {
      out.writeCharCode(0xf0 | (cp >> 18));
      out.writeCharCode(0x80 | ((cp >> 12) & 0x3f));
      out.writeCharCode(0x80 | ((cp >> 6) & 0x3f));
      out.writeCharCode(0x80 | (cp & 0x3f));
    }
  }
  return out.toString();
}

/// Encodes a string as UTF-8.
Uint8List encodeUtf8(String text) => binaryToBytes(encodeUtf8Binary(text));

/// Parses hex (whitespace allowed) into bytes.
Uint8List hexToBytes(String hex) {
  final clean = hex.replaceAll(RegExp(r'\s+'), '');
  if (clean.length % 2 != 0 || RegExp(r'[^0-9a-fA-F]').hasMatch(clean)) {
    throw RangeError('not hex');
  }
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

/// Formats bytes as upper-case hex.
String bytesToHex(Uint8List bytes, {bool upper = true}) {
  final out = StringBuffer();
  for (final b in bytes) {
    final s = b.toRadixString(16).padLeft(2, '0');
    out.write(upper ? s.toUpperCase() : s);
  }
  return out.toString();
}
