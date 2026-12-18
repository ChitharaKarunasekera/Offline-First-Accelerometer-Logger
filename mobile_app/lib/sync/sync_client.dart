import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../data/outbox_db.dart';
import '../data/reading.dart';

/// Uploads unsent readings to the backend in batches.
///
/// A reading is marked as sent only after the backend lists its uuid in the
/// response. If a request fails, the readings stay in the outbox for the next
/// attempt, and the backend ignores any that were stored earlier.
class SyncClient {
  SyncClient(this._db, {http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? kBackendBaseUrl;

  final OutboxDb _db;
  final http.Client _client;
  final String _baseUrl;

  /// Syncs until the outbox is empty. Returns the number of readings acknowledged.
  Future<int> syncAll({required String deviceId}) async {
    var total = 0;
    while (true) {
      final batch = await _db.nextUnsent(kSyncBatchSize);
      if (batch.isEmpty) break;

      final acknowledged = await _uploadBatch(deviceId, batch);
      final acknowledgedUuids = batch
          .where((r) => acknowledged.contains(r.uuid))
          .map((r) => r.uuid)
          .toList();
      if (acknowledgedUuids.isEmpty) {
        throw Exception('Backend acknowledged none of ${batch.length} readings');
      }
      await _db.markSent(acknowledgedUuids);
      total += acknowledgedUuids.length;
    }
    return total;
  }

  /// Returns the uuids the backend now holds for this batch.
  Future<Set<String>> _uploadBatch(String deviceId, List<Reading> batch) async {
    final response = await _client
        .post(
          Uri.parse('$_baseUrl/readings/batch'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'device_id': deviceId,
            'readings': batch.map((r) => r.toJson()).toList(),
          }),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != 200) {
      throw Exception('Upload failed with HTTP ${response.statusCode}');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return (body['stored'] as List).cast<String>().toSet();
  }

  void close() => _client.close();
}
