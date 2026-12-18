import 'dart:async';

import 'package:sensors_plus/sensors_plus.dart';
import 'package:uuid/uuid.dart';

import '../config.dart';
import '../data/outbox_db.dart';
import '../data/reading.dart';

/// Records accelerometer samples into the local outbox.
/// Samples are buffered in memory and written in batches
class AccelerometerLogger {
  AccelerometerLogger(this._db);

  final OutboxDb _db;
  final _uuid = const Uuid();
  final List<Reading> _buffer = [];

  StreamSubscription<AccelerometerEvent>? _sub;
  Timer? _flushTimer;
  int _nextSeq = 1;
  int _captured = 0;

  bool get isRunning => _sub != null;
  int get captured => _captured;

  Future<void> start() async {
    if (isRunning) return;
    _nextSeq = await _db.nextSeq();
    _sub = accelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(_onEvent);
    _flushTimer = Timer.periodic(kFlushInterval, (_) async {
      try {
        await flush();
      } catch (_) {
        // Readings stay buffered and are retried on the next flush.
      }
    });
  }

  void _onEvent(AccelerometerEvent event) {
    _buffer.add(Reading(
      uuid: _uuid.v4(),
      seq: _nextSeq++,
      tsMs: DateTime.now().millisecondsSinceEpoch,
      x: event.x,
      y: event.y,
      z: event.z,
    ));
  }

  /// Writes buffered readings to the database.
  Future<void> flush() async {
    if (_buffer.isEmpty) return;
    final pending = List<Reading>.from(_buffer);
    _buffer.clear();
    try {
      await _db.insertAll(pending);
      _captured += pending.length;
    } catch (_) {
      _buffer.insertAll(0, pending);
      rethrow;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush();
  }
}
