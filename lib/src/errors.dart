// Errors and faults shared by the encoders and builders.

/// Thrown when the encoder or builder declines to write something the spec does not allow.
class AprsEncodeError implements Exception {
  /// The reason as a code a program can act on; the message is for people and is not stable.
  final String code;

  /// A sentence saying why the data was refused.
  final String message;

  AprsEncodeError(this.message, [this.code = 'does-not-read-back']);

  @override
  String toString() => message;
}

/// A fault noted while the rest of the data is checked; just a code and a reason.
class ShapeFault {
  final String code;
  final String message;
  const ShapeFault(this.code, this.message);
}
