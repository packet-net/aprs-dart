// State shared by the information field decoders: the options, the diagnostics so far, and how
// a defect is tolerated or rejected.

import '../bytes.dart';
import '../diagnostics.dart';

/// Thrown inside the decoders when the packet is rejected; caught at the top.
class Rejected implements Exception {
  final String code;
  Rejected(this.code);
}

class DecodeContext {
  final ParseOptions options;

  /// The destination address (Mic-E carries half its position there).
  final String destination;

  final List<Diagnostic> diagnostics = [];
  bool _nonUtf8Reported = false;

  DecodeContext(this.options, this.destination);

  void info(String code) {
    diagnostics.add(diagnostic('info', code));
  }

  /// Rejects the packet: an error, then nothing more is decoded.
  Never fail(String code) {
    diagnostics.add(diagnostic('error', code));
    throw Rejected(code);
  }

  /// A tolerable defect: a warning when tolerated, else the packet is rejected.
  void tolerate(String code) {
    if (options.tolerates(code)) {
      diagnostics.add(diagnostic('warning', code));
    } else {
      fail(code);
    }
  }

  /// A tolerable defect that a strict decoder reads differently rather than rejecting: returns
  /// whether it is tolerated, with a warning if so.
  bool allows(String code) {
    if (!options.tolerates(code)) return false;
    diagnostics.add(diagnostic('warning', code));
    return true;
  }

  /// Decodes a text field from its bytes (a binary string): UTF-8, or when it is not valid UTF-8,
  /// the whole field as Latin-1 with one `non-utf8-text` warning for the packet. Then, last, the
  /// text's control characters are judged: one `control-character-in-text` warning for the text
  /// (`judgeControl` false for text that is data, which is not judged).
  String text(String binary, [bool judgeControl = true]) {
    var result = binary;
    if (!isAscii(binary)) {
      final decoded = decodeUtf8Binary(binary);
      if (decoded != null) {
        result = decoded;
      } else if (!_nonUtf8Reported) {
        _nonUtf8Reported = true;
        tolerate('non-utf8-text');
      }
    }
    if (judgeControl) judgeControlText(result);
    return result;
  }

  /// Judges a text's control characters: a byte below 0x20 or 0x7F, one warning for the text.
  void judgeControl(String text) => judgeControlText(text);

  void judgeControlText(String text) {
    if (CONTROL_RE.hasMatch(text)) tolerate('control-character-in-text');
  }
}

/// A control character: below U+0020, or U+007F.
final RegExp CONTROL_RE = RegExp(r'[\x00-\x1f\x7f]');
