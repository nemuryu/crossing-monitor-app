import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/car_event.dart';

/// Service layer for statistics-related data fetching and aggregation.
///
/// Notes:
/// - Fetches paginated `vehicles` rows from Supabase with optional server-side
///   date/camera filters, then joins related `media`.
/// - Reports incremental progress via an optional callback.
/// - Provides local (client-side) time-of-day filtering and simple aggregations.
class StatisticsDataService {
  final SupabaseClient client;

  StatisticsDataService(this.client);

  /// Fetches events from Supabase in pages and returns up to [maxRecords].
  ///
  /// Behavior preserved:
  /// - Page size fixed at 500 and iterates until either maxRecords reached or
  ///   fewer than a page returned.
  /// - Applies `startDate`, `endDate`, and `selectedCameras` on the server.
  /// - Orders by `timestamp` ascending and uses `.range(from, to)` paging.
  /// - Loads related `media` for each chunk and builds [CarEvent]s.
  /// - Calls [onProgress] with `(events.length / maxRecords).clamp(0, 1)`.
  Future<List<CarEvent>> fetchFilteredEvents({
    DateTime? startDate,
    DateTime? endDate,
    List<String> selectedCameras = const [],
    int maxRecords = 5000,
    void Function(double progress)? onProgress,
  }) async {
    final List<CarEvent> events = [];
    int page = 0;
    const int pageSize = 500;

    while (events.length < maxRecords) {
      final from = page * pageSize;
      final to = from + pageSize - 1;

      // Base query
      var query = client.from('vehicles').select('*');

      if (startDate != null) {
        query = query.gte('date', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('date', endDate.toIso8601String());
      }
      if (selectedCameras.isNotEmpty) {
        query = query.inFilter('site', selectedCameras);
      }

      // Sort + range paging (ascending timestamp as in original)
      final vehicleRes =
          await query.order('timestamp', ascending: true).range(from, to);

      final vehicleData = (vehicleRes as List<dynamic>?) ?? [];
      if (vehicleData.isEmpty) break;

      // Collect ids for media lookup
      final vehicleIds = vehicleData.map((v) => v['id'] as int).toList();

      // Related media
      final mediaRes = await client
          .from('media')
          .select()
          .filter('vehicle_id', 'in', '(${vehicleIds.join(',')})');

      final mediaData = (mediaRes as List<dynamic>?) ?? [];

      // Group media by vehicle_id
      final Map<int, List<Map<String, dynamic>>> mediaByVehicle = {};
      for (var media in mediaData) {
        final id = media['vehicle_id'] as int;
        mediaByVehicle.putIfAbsent(id, () => []).add(media);
      }

      // Build events for this chunk
      final chunkEvents = vehicleData.map<CarEvent>((vehicle) {
        final media = mediaByVehicle[vehicle['id']] ?? [];
        return CarEvent.fromJson(vehicle, media);
      });

      events.addAll(chunkEvents);
      page++;

      // Progress callback
      if (onProgress != null) {
        onProgress((events.length / maxRecords).clamp(0, 1));
      }

      // Stop if received less than a full page
      if (vehicleData.length < pageSize) break;
    }

    // Enforce hard cap
    return events.take(maxRecords).toList();
  }

  /// Filters [events] by time-of-day window.
  ///
  /// Returns [events] unchanged if both times are null.
  List<CarEvent> applyTimeFilters(
    List<CarEvent> events, {
    TimeOfDay? startTime,
    TimeOfDay? endTime,
  }) {
    if (startTime == null && endTime == null) return events;

    return events.where((event) {
      final dt = DateTime.parse('${event.date} ${event.time}');
      final t = TimeOfDay(hour: dt.hour, minute: dt.minute);
      return (startTime == null || _afterOrEqual(t, startTime)) &&
          (endTime == null || _beforeOrEqual(t, endTime));
    }).toList();
  }

  // Time-of-day comparisons (inclusive).
  bool _afterOrEqual(TimeOfDay a, TimeOfDay b) =>
      a.hour > b.hour || (a.hour == b.hour && a.minute >= b.minute);

  bool _beforeOrEqual(TimeOfDay a, TimeOfDay b) =>
      a.hour < b.hour || (a.hour == b.hour && a.minute <= b.minute);

  /// Computes simple summary stats:
  /// - total, stopped, notStopped, avgDistance (of stopped events).
  Map<String, dynamic> computeStats(List<CarEvent> events) {
    final stopped = events.where((e) => e.stopped).length;
    final notStopped = events.length - stopped;
    final avgDist = stopped > 0
        ? events
                .where((e) => e.stopped)
                .map((e) => e.stopDistance)
                .reduce((a, b) => a + b) /
            stopped
        : 0.0;
    return {
      'total': events.length,
      'stopped': stopped,
      'notStopped': notStopped,
      'avgDistance': avgDist,
    };
  }

  /// Counts non-stopped events per hour (0–23).
  Map<int, int> groupByHour(List<CarEvent> events) {
    final map = <int, int>{};
    for (var e in events.where((e) => !e.stopped)) {
      final hour = int.parse(e.time.split(':')[0]);
      map[hour] = (map[hour] ?? 0) + 1;
    }
    return map;
  }

  /// Counts non-stopped events per camera.
  Map<String, int> groupByCamera(List<CarEvent> events) {
    final map = <String, int>{};
    for (var e in events.where((e) => !e.stopped)) {
      map[e.cameraId] = (map[e.cameraId] ?? 0) + 1;
    }
    return map;
  }


  /// Compares counts of non-stopped events across two date ranges.
  Map<String, int> compareRanges(
      List<CarEvent> events, DateTimeRange? rangeA, DateTimeRange? rangeB) {
    int countRange(DateTimeRange? range) {
      if (range == null) return 0;
      return events.where((e) {
        final dt = DateTime.parse('${e.date} ${e.time}');
        return !e.stopped && dt.isAfter(range.start) && dt.isBefore(range.end);
      }).length;
    }

    return {
      'Range A': countRange(rangeA),
      'Range B': countRange(rangeB),
    };
  }
}
