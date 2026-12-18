/// One accelerometer sample, as stored in the local outbox.
class Reading {
  const Reading({
    required this.uuid,
    required this.seq,
    required this.tsMs,
    required this.x,
    required this.y,
    required this.z,
  });

  /// Globally unique id; the backend uses it to ignore duplicate uploads.
  final String uuid;

  /// Per-device sequence number, used to detect gaps.
  final int seq;

  /// Phone wall-clock time in milliseconds since the Unix epoch.
  final int tsMs;

  final double x;
  final double y;
  final double z;

  Map<String, Object?> toRow() => {
        'uuid': uuid,
        'seq': seq,
        'ts_ms': tsMs,
        'x': x,
        'y': y,
        'z': z,
        'sent': 0,
      };

  factory Reading.fromRow(Map<String, Object?> row) => Reading(
        uuid: row['uuid'] as String,
        seq: row['seq'] as int,
        tsMs: row['ts_ms'] as int,
        x: (row['x'] as num).toDouble(),
        y: (row['y'] as num).toDouble(),
        z: (row['z'] as num).toDouble(),
      );

  Map<String, Object> toJson() => {
        'uuid': uuid,
        'seq': seq,
        'ts_ms': tsMs,
        'x': x,
        'y': y,
        'z': z,
      };
}
