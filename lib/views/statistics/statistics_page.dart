import 'dart:convert';
import 'dart:html' as html;
import 'dart:math';

import 'package:csv/csv.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/services/supabase_client.dart';
import '../../models/car_event.dart';

/// Statistics dashboard for vehicle events:
/// - Fetches events from Supabase in pages (cursor by `timestamp`).
/// - Provides local filtering by date/time/camera.
/// - Renders summary stats and several charts with fl_chart.
/// - Exports the *filtered* dataset to CSV (via `dart:html` on web).
class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key});

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  // ======================
  // Data & progress state
  // ======================
  List<CarEvent> allEvents = [];
  bool isLoading = true;

  // ======================
  // Filter state (local)
  // ======================
  DateTime? startDate;
  DateTime? endDate;
  DateTime? lastTimestamp;
  TimeOfDay? startTime;
  TimeOfDay? endTime;
  List<String> selectedCameras = [];
  DateTimeRange? rangeA;
  DateTimeRange? rangeB;

  // Class-level constants (duplicated locally inside fetch method)
  static const int pageSize = 500;
  static const int maxPages = 20; // fetch up to 10,000 entries (500 * 20)
  int progressPage = 0;

  @override
  void initState() {
    super.initState();
    fetchEventsFromSupabase();
  }

  // ===========================================================================
  // Data fetching (paged, descending by timestamp)
  // ===========================================================================

  /// Fetch events from Supabase using timestamp paging.
  /// - Local `pageSize` and `maxPages` shadow class-level constants.
  /// - Applies date/camera filters to the server query.
  /// - Uses `lastTimestamp` as a cursor to fetch older rows.
  /// - Emits a 100ms delay per page to show progress.
  Future<void> fetchEventsFromSupabase() async {
    final client = SupabaseManager.client;

    // Local constants intentionally shadow class-level ones.
    const int pageSize = 500;
    const int maxPages = 20;
    List<CarEvent> aggregatedEvents = [];

    setState(() {
      isLoading = true;
      progressPage = 0;
      lastTimestamp = null;
    });

    try {
      for (int page = 0; page < maxPages; page++) {
        // Base selection
        var query = client.from('vehicles').select(
            'id, timestamp, stopped, stop_duration, stop_distance, date, time, site, license_plate');

        // Apply filters
        if (startDate != null) {
          query = query.gte('date', startDate!.toIso8601String());
        }
        if (endDate != null) {
          query = query.lte('date', endDate!.toIso8601String());
        }
        if (selectedCameras.isNotEmpty) {
          query = query.inFilter('site', selectedCameras);
        }
        if (lastTimestamp != null) {
          query = query.lt('timestamp', lastTimestamp!.toIso8601String());
        }

        final vehicleRes =
            await query.order('timestamp', ascending: false).limit(pageSize);

        final vehicleData = vehicleRes as List<dynamic>? ?? [];
        if (vehicleData.isEmpty) break;

        final pageEvents = vehicleData.map<CarEvent>((v) {
          return CarEvent.fromJson(v, []);
        }).toList();

        aggregatedEvents.addAll(pageEvents);

        // Update cursor (fetch older rows next)
        lastTimestamp = DateTime.parse(vehicleData.last['timestamp']);

        setState(() {
          progressPage = page + 1;
          allEvents = List.from(aggregatedEvents);
        });

        // Small delay to visualize progress
        await Future.delayed(const Duration(milliseconds: 100));
      }

      setState(() {
        allEvents = aggregatedEvents;
        isLoading = false;
      });
    } catch (e, stack) {
      print('Error fetching paginated data: $e');
      print(stack);
      setState(() => isLoading = false);
    }
  }

  // ===========================================================================
  // Derived filtered list (client-side)
  // ===========================================================================

  /// Returns events after applying local date/time/camera filters.
  List<CarEvent> get filteredEvents {
    return allEvents.where((event) {
      // Compose date+time into a DateTime
      final eventDateTime = DateTime.parse('${event.date} ${event.time}');

      // Date filter
      final dateMatch = (startDate == null ||
              !eventDateTime.isBefore(startDate!)) &&
          (endDate == null ||
              !eventDateTime.isAfter(endDate!.add(const Duration(days: 1))));

      // Time-of-day filter
      final timeMatch = () {
        if (startTime == null && endTime == null) return true;
        final eventTime =
            TimeOfDay(hour: eventDateTime.hour, minute: eventDateTime.minute);
        final afterStart =
            startTime == null || _isAfterOrEqual(eventTime, startTime!);
        final beforeEnd =
            endTime == null || _isBeforeOrEqual(eventTime, endTime!);
        return afterStart && beforeEnd;
      }();

      // Camera filter
      final cameraMatch =
          selectedCameras.isEmpty || selectedCameras.contains(event.cameraId);
      return dateMatch && timeMatch && cameraMatch;
    }).toList();
  }

  // Time-of-day helpers
  bool _isAfterOrEqual(TimeOfDay a, TimeOfDay b) =>
      a.hour > b.hour || (a.hour == b.hour && a.minute >= b.minute);

  bool _isBeforeOrEqual(TimeOfDay a, TimeOfDay b) =>
      a.hour < b.hour || (a.hour == b.hour && a.minute <= b.minute);

  // ===========================================================================
  // Build
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final stopped = filteredEvents.where((e) => e.stopped).length;
    final total = filteredEvents.length;
    final notStopped = total - stopped;
    final stoppedEvents = filteredEvents.where((e) => e.stopped).toList();
    final avgDistance = stoppedEvents.isNotEmpty
        ? stoppedEvents.map((e) => e.stopDistance).reduce((a, b) => a + b) /
            stoppedEvents.length
        : 0.0;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text("Statistics"),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Align(
                  alignment: Alignment.center,
                  child: ElevatedButton.icon(
                    onPressed: _exportCSV,
                    icon: const Icon(Icons.download),
                    label: const Text("Export Filtered Data as CSV"),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                /*const Text(
                  "Statistics Dashboard",
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
                 */
                const SizedBox(height: 20),

                // Filter controls (inline card)
                Center(
                  child: Card(
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text("Filter Controls",
                              style: TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              ElevatedButton(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: startDate ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2030),
                                  );
                                  if (picked != null)
                                    setState(() => startDate = picked);
                                },
                                child: Text(startDate == null
                                    ? "Start Date"
                                    : "Start: ${startDate!.toLocal().toString().split(' ')[0]}"),
                              ),
                              ElevatedButton(
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: endDate ?? DateTime.now(),
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2030),
                                  );
                                  if (picked != null)
                                    setState(() => endDate = picked);
                                },
                                child: Text(endDate == null
                                    ? "End Date"
                                    : "End: ${endDate!.toLocal().toString().split(' ')[0]}"),
                              ),
                              Wrap(
                                spacing: 8,
                                children:
                                    ['Seewalchen', 'Straßwalchen'].map((cam) { // More sites addable (fetchable)
                                  final isSelected =
                                      selectedCameras.contains(cam);
                                  return FilterChip(
                                    label: Text(cam),
                                    selected: isSelected,
                                    onSelected: (val) => setState(() {
                                      val
                                          ? selectedCameras.add(cam)
                                          : selectedCameras.remove(cam);
                                    }),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                // Summary stats
                _buildStatsCards(total, stopped, notStopped, avgDistance),

                const SizedBox(height: 20),

                // Charts container
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text(
                          "Charts and Visualizations",
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),

                        // Chart tiles
                        ExpansionTile(
                          title: const Text("Stop Status"),
                          children: [
                            _buildStopStatusPieChart(stopped, notStopped)
                          ],
                        ),
                        ExpansionTile(
                          title: const Text("Violations by Hour"),
                          children: [_buildViolationLineChart()],
                        ),
                        ExpansionTile(
                          title: const Text("Stop Duration Histogram"),
                          children: [_buildStopDurationHistogram()],
                        ),
                        ExpansionTile(
                          title: const Text(
                              "Heatmap: Violations by Hour & Weekday"),
                          children: [_buildHeatmap()],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // Cards & small UI helpers
  // ===========================================================================

  Widget _buildStatsCards(
      int total, int stopped, int notStopped, double avgDistance) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _statCard("Total", "$total"),
        SizedBox(width: 15),
        _statCard("Stopped", "$stopped"),
        SizedBox(width: 15),
        _statCard("Not Stopped", "$notStopped"),
        SizedBox(width: 15),
        _statCard("Average Distance", "${avgDistance.toStringAsFixed(2)} m"),
      ],
    );
  }

  Widget _statCard(String title, String value) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(value, style: const TextStyle(fontSize: 18)),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // Charts
  // ===========================================================================

  Widget _buildStopStatusPieChart(int stopped, int notStopped) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text("Stop Status",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: PieChart(
            PieChartData(
              centerSpaceRadius: 30,
              sections: [
                PieChartSectionData(
                    value: stopped.toDouble(),
                    title: 'Stopped',
                    color: Colors.green,
                    titleStyle: const TextStyle(color: Colors.white)),
                PieChartSectionData(
                    value: notStopped.toDouble(),
                    title: 'Not Stopped',
                    color: Colors.red,
                    titleStyle: const TextStyle(color: Colors.white)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildViolationLineChart() {
    final Map<int, int> hourlyViolations = {};
    for (var event in filteredEvents) {
      if (!event.stopped) {
        final hour = int.parse(event.time.split(":")[0]);
        hourlyViolations[hour] = (hourlyViolations[hour] ?? 0) + 1;
      }
    }

    final spots = List.generate(
        24, (h) => FlSpot(h.toDouble(), (hourlyViolations[h] ?? 0).toDouble()));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text("Violations by Hour",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: LineChart(
            LineChartData(
              gridData: const FlGridData(show: true),
              borderData: FlBorderData(show: true),
              titlesData: FlTitlesData(
                leftTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: true)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 3,
                    getTitlesWidget: (value, _) => Text("${value.toInt()}h",
                        style: const TextStyle(fontSize: 10)),
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: Colors.blue,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: false),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Map<String, int> get violationsByCamera {
    final Map<String, int> data = {};
    for (var event in filteredEvents) {
      if (!event.stopped) {
        data[event.cameraId] = (data[event.cameraId] ?? 0) + 1;
      }
    }
    return data;
  }

  Widget _buildHeatmap() {
    // Prepare heatmap data (hour: 0–23, weekday: 0–6)
    final Map<int, Map<int, int>> heatmap = {};

    for (var e in filteredEvents.where((e) => !e.stopped)) {
      final dt = DateTime.parse("${e.date} ${e.time}");
      final hour = dt.hour;
      final weekday = dt.weekday % 7; // 1–7 → 0–6
      heatmap[hour] ??= {};
      heatmap[hour]![weekday] = (heatmap[hour]![weekday] ?? 0) + 1;
    }

    // Find max for scaling colors
    final maxValue = heatmap.values.expand((map) => map.values).fold(0, max);

    Color getCellColor(int count) {
      if (count == 0) return Colors.grey[100]!;
      final intensity = (count / maxValue).clamp(0, 1).toDouble();
      return Color.lerp(Colors.white, Colors.red, intensity)!;
    }

    List<TableRow> rows = [];

    // Header row
    rows.add(TableRow(
      children: [
        const Padding(padding: EdgeInsets.all(4), child: Text('Hour')),
        ...List.generate(
            7,
            (d) => Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(
                      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d],
                      textAlign: TextAlign.center),
                )),
      ],
    ));

    // Heatmap body
    for (int h = 0; h < 24; h++) {
      rows.add(TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.all(4),
            child: Text('$h:00'),
          ),
          ...List.generate(7, (d) {
            final count = heatmap[h]?[d] ?? 0;
            return Container(
              height: 24,
              color: getCellColor(count),
              alignment: Alignment.center,
              child: count > 0
                  ? Text('$count', style: const TextStyle(fontSize: 10))
                  : const SizedBox.shrink(),
            );
          }),
        ],
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Text("Heatmap: Violations by Hour & Weekday",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Table(
          border: TableBorder.all(color: Colors.grey.shade300),
          children: rows,
          defaultColumnWidth: const IntrinsicColumnWidth(),
        ),
      ],
    );
  }

  Widget _buildStopDurationHistogram() {
    final buckets = [0, 1, 2, 3, 5, 7, 10, 20];
    final Map<String, int> histogram = {};

    for (var e in filteredEvents) {
      if (!e.stopped) continue;
      for (int i = 0; i < buckets.length - 1; i++) {
        if (e.stopDuration >= buckets[i] && e.stopDuration < buckets[i + 1]) {
          final key = "${buckets[i]}–${buckets[i + 1]}s";
          histogram[key] = (histogram[key] ?? 0) + 1;
          break;
        }
      }
    }

    final entries = histogram.entries.toList();
    return _buildBarChart(entries, "Stop Duration Histogram");
  }

  Widget _buildBarChart(List<MapEntry<String, int>> data, String title) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        SizedBox(
          height: 250,
          child: BarChart(
            BarChartData(
              alignment: BarChartAlignment.spaceAround,
              barGroups: List.generate(data.length, (i) {
                return BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(toY: data[i].value.toDouble(), width: 16)
                  ],
                );
              }),
              titlesData: FlTitlesData(
                leftTitles:
                    const AxisTitles(sideTitles: SideTitles(showTitles: true)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, _) {
                        if (value.toInt() < 0 || value.toInt() >= data.length)
                          return const SizedBox();
                        return Transform.rotate(
                          angle: -45 * pi / 180, // Rotate 45 degrees
                          child: Text(data[value.toInt()].key,
                              style: const TextStyle(fontSize: 10)),
                        );
                      }),
                ),
              ),
              gridData: const FlGridData(show: true),
              borderData: FlBorderData(show: false),
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // CSV Export (web)
  // ===========================================================================

  void _exportCSV() {
    final rows = [
      [
        'Date',
        'Time',
        'Camera',
        'Stopped',
        'Stop Duration',
        'Stop Distance',
        'Plate'
      ]
    ];

    for (var e in filteredEvents) {
      rows.add([
        e.date,
        e.time,
        e.cameraId,
        e.stopped ? 'Yes' : 'No',
        e.stopDuration.toStringAsFixed(2),
        e.stopDistance.toStringAsFixed(2),
        e.licensePlate ?? 'N/A',
      ]);
    }

    final csv = const ListToCsvConverter().convert(rows);
    final bytes = utf8.encode(csv);
    final blob = html.Blob([bytes]);
    final url = html.Url.createObjectUrlFromBlob(blob);

    html.AnchorElement(href: url)
      ..setAttribute('download', 'filtered_data.csv')
      ..click();

    html.Url.revokeObjectUrl(url);
  }
}
