import 'package:is_flight_rules/is_flight_rules.dart';

/// For tests of rows that need nothing first.
extension GrantedNowOrNothing<G> on GrantUnderRules<G>? {
  /// The grant, or null when no row covers the action. An answer that needs
  /// an okay fails the test.
  G? get now => switch (this) {
    GrantedNow(:final grant) => grant,
    GrantedOnceOkayed() => throw StateError('needs an okay first'),
    null => null,
  };
}
