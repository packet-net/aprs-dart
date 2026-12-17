// Diagnostics and parse options.

import 'codes.dart';

/// Something the decoder noticed about a packet: a defect it tolerated (`warning`), one that
/// stopped it (`error`), or a remark (`info`, e.g. an obsolete format).
class Diagnostic {
  /// `info`, `warning` or `error`.
  final String severity;

  /// The code's id in the conformance vectors.
  final String code;

  /// A plain ASCII description.
  final String message;

  const Diagnostic(this.severity, this.code, this.message);

  @override
  String toString() => formatDiagnostic(this);
}

/// Makes a diagnostic with the standard description of its code.
Diagnostic diagnostic(String severity, String code, [String? detail]) {
  final meaning = diagnosticMeanings[code] ?? code;
  return Diagnostic(severity, code, detail == null || detail.isEmpty ? meaning : '$meaning $detail');
}

/// Formats a diagnostic as `severity:code`, the form the conformance vectors use.
String formatDiagnostic(Diagnostic d) => '${d.severity}:${d.code}';

/// Which defects the decoder tolerates. A lenient decoder (the default) tolerates every tolerable
/// code, with a warning; a strict one tolerates none. Each code can be switched on or off by itself.
class ParseOptions {
  /// Tolerates every tolerable defect, with a warning.
  static final ParseOptions lenient = ParseOptions._(Set<String>.unmodifiable(tolerableCodes));

  /// Tolerates nothing.
  static final ParseOptions strict = ParseOptions._(const <String>{});

  final Set<String> _tolerated;

  ParseOptions._(this._tolerated);

  /// Options that tolerate exactly these codes.
  factory ParseOptions.tolerating(Iterable<String> codes) {
    final set = <String>{};
    for (final code in codes) {
      if (!isTolerable(code)) throw RangeError('$code is not a tolerable code');
      set.add(code);
    }
    return ParseOptions._(Set<String>.unmodifiable(set));
  }

  /// These options, also tolerating [code].
  ParseOptions withCode(String code) {
    if (!isTolerable(code)) throw RangeError('$code is not a tolerable code');
    final set = <String>{..._tolerated, code};
    return ParseOptions._(Set<String>.unmodifiable(set));
  }

  /// These options, no longer tolerating [code].
  ParseOptions without(String code) {
    if (!isTolerable(code)) return this;
    final set = <String>{..._tolerated}..remove(code);
    return ParseOptions._(Set<String>.unmodifiable(set));
  }

  /// Whether [code] is tolerated.
  bool tolerates(String code) => _tolerated.contains(code);

  /// The tolerated codes.
  List<String> get toleratedCodes => _tolerated.toList(growable: false);
}
