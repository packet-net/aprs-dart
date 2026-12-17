// What the encoder is given is checked for shape before anything reads it, so that data built by
// hand (and not checked by the type system) is refused with a reason, never with a TypeError.

import '../types.dart';
import './common.dart';

export './common.dart' show pendingShapeFaults, strayFields;

/// How many third-party packets may enclose one another (vectors interpretations.md).
const int MAX_THIRD_PARTY_DEPTH = 4;

const Set<String> _knownTypes = {
  'position',
  'object',
  'item',
  'mic-e',
  'message',
  'ack',
  'reject',
  'bulletin',
  'nws-bulletin',
  'telemetry-names',
  'telemetry-units',
  'telemetry-coefficients',
  'telemetry-bits',
  'directed-query',
  'status',
  'telemetry',
  'weather',
  'raw-weather',
  'nmea',
  'maidenhead-beacon',
  'query',
  'capabilities',
  'third-party',
  'user-defined',
  'test',
  'agrelo-df',
  'unrecognized',
};

/// Checks the data's shape and gives it back. A missing required field is `missing-field`, one of
/// the wrong kind `malformed`, and third-party packets nested more than four deep are
/// `invalid-third-party-header`; the chain is walked without recursion, so data nested thousands
/// deep is refused, not a stack overflow.
AprsData checkShape(AprsData data) {
  var level = data;
  var depth = 0;
  while (true) {
    if (level.type.isEmpty) refuse('missing-field', 'the data has no type');
    if (!_knownTypes.contains(level.type)) {
      refuse('not-encodable', 'there is no data of type ${level.type}');
    }
    if (level.type != 'third-party') break;
    depth++;
    if (depth > MAX_THIRD_PARTY_DEPTH) {
      refuse('invalid-third-party-header', 'third-party packets nest at most four deep');
    }
    if (level is! ThirdParty) break;
    final packet = level.packet;
    level = packet.data;
  }
  return data;
}

/// Runs a public encoding step so that it can only fail with an `AprsEncodeError`: anything else
/// thrown on the way (a value of a kind the step cannot use, deep inside optional data) is refused
/// as `malformed`.
T guarded<T>(T Function() step, [String code = 'malformed']) {
  try {
    return step();
  } on AprsEncodeError {
    rethrow;
  } catch (e) {
    throw AprsEncodeError('the data is not of a shape this encoder can use: $e', code);
  }
}
