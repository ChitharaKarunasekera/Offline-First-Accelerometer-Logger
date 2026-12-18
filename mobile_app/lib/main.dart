import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'data/outbox_db.dart';
import 'logging/accelerometer_logger.dart';
import 'sync/sync_client.dart';

void main() {
  runApp(const OffSenseApp());
}

class OffSenseApp extends StatelessWidget {
  const OffSenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OffSense',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const LoggerScreen(),
    );
  }
}

class LoggerScreen extends StatefulWidget {
  const LoggerScreen({super.key});

  @override
  State<LoggerScreen> createState() => _LoggerScreenState();
}

class _LoggerScreenState extends State<LoggerScreen> {
  // Generated once per install for now; persisting it is a later step.
  final String _deviceId = const Uuid().v4();

  OutboxDb? _db;
  AccelerometerLogger? _logger;
  SyncClient? _sync;
  Timer? _refresh;

  int _pending = 0;
  String _status = 'Starting...';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final db = await OutboxDb.open();
    if (!mounted) return;
    setState(() {
      _db = db;
      _logger = AccelerometerLogger(db);
      _sync = SyncClient(db);
      _status = 'Ready';
    });
    _refresh = Timer.periodic(const Duration(seconds: 1), (_) => _refreshCounts());
    await _refreshCounts();
  }

  Future<void> _refreshCounts() async {
    final db = _db;
    if (db == null) return;
    final pending = await db.pendingCount();
    if (mounted) setState(() => _pending = pending);
  }

  Future<void> _toggleLogging() async {
    final logger = _logger;
    if (logger == null) return;
    await _run(() async {
      if (logger.isRunning) {
        await logger.stop();
        _status = 'Logging stopped';
      } else {
        await logger.start();
        _status = 'Logging accelerometer';
      }
    });
  }

  Future<void> _syncNow() async {
    final sync = _sync;
    if (sync == null) return;
    await _run(() async {
      _status = 'Syncing...';
      final sent = await sync.syncAll(deviceId: _deviceId);
      _status = 'Synced $sent readings';
    });
  }

  /// Runs an action with the busy flag set and reports any error to the user.
  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _status = 'Error: $e';
    } finally {
      await _refreshCounts();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _logger?.stop();
    _sync?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final running = _logger?.isRunning ?? false;
    final captured = _logger?.captured ?? 0;
    final ready = _db != null;

    return Scaffold(
      appBar: AppBar(title: const Text('OffSense')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Device: $_deviceId',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 20),
            Text('Logging: ${running ? "ON" : "OFF"}',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Readings captured: $captured'),
            Text('Waiting to sync: $_pending'),
            Text('Status: $_status'),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: (!ready || _busy) ? null : _toggleLogging,
              child: Text(running ? 'Stop logging' : 'Start logging'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: (!ready || _busy || running) ? null : _syncNow,
              child: const Text('Sync now'),
            ),
          ],
        ),
      ),
    );
  }
}
