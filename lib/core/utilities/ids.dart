import 'dart:math';

final _random = Random.secure();

/// Random 128-bit hex id. Records use these rather than auto-increment numbers
/// so that backups from two devices can be merged without id clashes.
String newId() => List.generate(
  16,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
