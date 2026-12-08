/// A trajectory's flight rules: the live rules table, which decides what may
/// leave this machine, to where, as whom, and which call settings a person
/// may choose; and the makeup a trajectory is fixed with at admission.
library;

export 'src/grants.dart' hide keepsHash, readKeeps, sameKeeps;
export 'src/path_pattern.dart';
export 'src/rules_table.dart';
export 'src/trajectory_makeup.dart';
