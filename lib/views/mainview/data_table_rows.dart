import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/services/supabase_client.dart';
import '../../models/car_event.dart';
import 'widgets/filter_section.dart';
import 'widgets/video_player_widget.dart';

/// A paginated, filterable list of vehicle crossing events backed by Supabase.
///
/// Notes:
/// - Fetches a page of `vehicles` along with related `media` (videos).
/// - Supports client-side sorting and server-side filtering.
/// - Opens a video popup for an event when available.
class DataTableRows extends StatefulWidget {
  const DataTableRows({super.key});

  @override
  State<DataTableRows> createState() => _DataTableRowsState();
}

class _DataTableRowsState extends State<DataTableRows> {
  // =======================
  // Data & pagination state
  // =======================
  List<CarEvent> allEvents = [];
  bool isLoading = true;

  int currentPage = 0;
  final int pageSize = 20;

  int get totalPages => (totalItems / pageSize).ceil();
  int totalItems = 0;

  // =======================
  // Filter state
  // =======================
  String licenseQuery = '';
  List<String> selectedCameras = [];
  double minStopDuration = 0;
  bool onlyAfterLine = false;
  bool onlyRushHour = false;

  DateTime? startDate;
  DateTime? endDate;
  TimeOfDay? startTime;
  TimeOfDay? endTime;

  bool filterStopped = false;
  bool filterNotStopped = false;
  bool filterDistanceOver2m = false;
  bool filterPlateRecognized = false;
  bool filterMissingVideo = false;

  bool filtersExpanded = false;

  // ================
  // Sorting state
  // ================
  String? sortField = 'timestamp';
  bool sortAscending = false;

  // =======================
  // Selection / UI state
  // =======================
  Set<int> watchedIndices = {};
  int? selectedIndex;

  @override
  void initState() {
    super.initState();
    fetchEventsFromSupabase();
  }

  // ===========================================================================
  // Data fetching
  // ===========================================================================

  /// Fetch vehicle entries from Supabase applying the current filters/sort/page.
  ///
  /// Implementation preserves the original flow:
  /// 1) A count-like query by selecting `id` and counting client-side.
  /// 2) A data query with the same filters, ordered and ranged.
  /// 3) A lookup in `media` table for related videos.
  Future<void> fetchEventsFromSupabase() async {
    final client = SupabaseManager.client;

    setState(() {
      isLoading = true;
    });

    try {
      final from = currentPage * pageSize;
      final to = (currentPage + 1) * pageSize - 1;

      var countQuery = client.from('vehicles').select('id');

      // Apply filters (mirror the data query filters)
      if (licenseQuery.trim().isNotEmpty) {
        countQuery = countQuery.ilike('license_plate', '%$licenseQuery%');
      }
      if (minStopDuration > 0) {
        countQuery = countQuery.gte('stop_duration', minStopDuration);
      }
      if (filterStopped) {
        countQuery = countQuery.eq('stopped', true);
      }
      if (filterNotStopped) {
        countQuery = countQuery.eq('stopped', false);
      }
      if (filterDistanceOver2m) {
        countQuery = countQuery.gt('stop_distance', 2.0);
      }
      if (filterPlateRecognized) {
        countQuery = countQuery.not('license_plate', 'is', null);
      }
      if (startDate != null) {
        countQuery = countQuery.gte('date', startDate!.toIso8601String());
      }
      if (endDate != null) {
        countQuery = countQuery.lte('date', endDate!.toIso8601String());
      }
      if (selectedCameras.isNotEmpty) {
        final camList = selectedCameras.join(',');
        countQuery = countQuery.inFilter('site', selectedCameras);
      }

      final countResult = await countQuery;
      totalItems = (countResult as List).length;

      var query = client.from('vehicles').select('*');

      if (licenseQuery.trim().isNotEmpty) {
        query = query.ilike('license_plate', '%$licenseQuery%');
      }
      if (minStopDuration > 0) {
        query = query.gte('stop_duration', minStopDuration);
      }
      if (filterStopped) {
        query = query.eq('stopped', true);
      }
      if (filterNotStopped) {
        query = query.eq('stopped', false);
      }
      if (filterDistanceOver2m) {
        query = query.gt('stop_distance', 2.0);
      }
      if (filterPlateRecognized) {
        query = query.not('license_plate', 'is', null);
      }
      if (startDate != null) {
        query = query.gte('date', startDate!.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('date', endDate!.toIso8601String());
      }
      if (selectedCameras.isNotEmpty) {
        final camList = selectedCameras.join(',');
        query = query.inFilter('site', selectedCameras);
      }

      final vehicleRes = await query
          .order(sortField ?? 'timestamp', ascending: sortAscending)
          .range(from, to);

      final vehicleData = (vehicleRes as List<dynamic>?) ?? [];

      if (vehicleData.isEmpty) {
        setState(() {
          allEvents = [];
          totalItems = 0;
          isLoading = false;
        });
        return;
      }

      final vehicleIds = vehicleData.map((v) => v['id'] as int).toList();

      final mediaRes = await client
          .from('media')
          .select()
          .filter('vehicle_id', 'in', '(${vehicleIds.join(',')})')
          .eq('is_video', true);

      final mediaData = (mediaRes as List<dynamic>?) ?? [];

      // Group media by vehicle_id
      final Map<int, List<Map<String, dynamic>>> mediaByVehicle = {};
      for (var media in mediaData) {
        final id = media['vehicle_id'] as int;
        mediaByVehicle.putIfAbsent(id, () => []).add(media);
      }

      // Build events
      final fetchedEvents = vehicleData.map<CarEvent>((vehicle) {
        final media = mediaByVehicle[vehicle['id']] ?? [];
        return CarEvent.fromJson(vehicle, media);
      }).toList();

      setState(() {
        allEvents = fetchedEvents;
        isLoading = false;
      });
    } catch (e, stack) {
      if (kDebugMode) {
        print('Error fetching data: $e');
        print(stack);
      }
      setState(() => isLoading = false);
    }
  }

  // ===========================================================================
  // Filters / Sort / Pagination handlers
  // ===========================================================================

  /// Wraps a setState mutation for filters and resets to page 0, then refetches.
  void _onFilterChanged(Function update) {
    setState(() {
      update();
      currentPage = 0; // Reset page when filtering
    });
    fetchEventsFromSupabase();
  }


  /// Toggle sort field/direction, reset to page 0, then refetch.
  void _onSortChanged(String fieldKey) {
    setState(() {
      if (sortField != fieldKey) {
        sortField = fieldKey;
        sortAscending = true;
      } else {
        sortAscending = !sortAscending;
      }
      currentPage = 0;
    });
    fetchEventsFromSupabase();
  }

  /// Go to a page index (0-based) and refetch.
  void _onPageChanged(int page) {
    setState(() {
      currentPage = page;
    });
    fetchEventsFromSupabase();
  }

  /// Rush-hour helper: returns true if the given "HH:mm" is in 07:00–08:59.
  /// (Present but not used in filters.)
  bool _isRushHour(String time) {
    final parts = time.split(':').map(int.parse).toList();
    final hour = parts[0];
    final minute = parts[1];
    return hour == 7 || (hour == 8 && minute <= 59);
  }

  // ===========================================================================
  // Video popup
  // ===========================================================================

  /// Opens a dialog with the video player for the event at [index].
  void _showVideoPopup(BuildContext context, int index) {
    final event = allEvents[index];

    // Respect original early return if no video path.
    if (event.videoPath == null) return;

    setState(() {
      selectedIndex = index;
      watchedIndices.add(index);
    });

    final playbackSpeedNotifier = ValueNotifier<double>(1.0);

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Dialog(
              insetPadding: const EdgeInsets.all(20),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Container(
                width: MediaQuery.of(context).size.width * 0.55,
                height: MediaQuery.of(context).size.height * 0.55,
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Expanded(
                      child: VideoPlayerWidget(
                        key: ValueKey(index),
                        videoUrl: event.videoPath!, // TODO: replace this with actual DB Path
                        autoplay: true,
                        playbackSpeedNotifier: playbackSpeedNotifier,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text("Speed:"),
                        DropdownButton<double>(
                          value: playbackSpeedNotifier.value,
                          items: [0.5, 1.0, 1.5, 2.0]
                              .map((speed) => DropdownMenuItem(
                                    value: speed,
                                    child: Text('${speed}x'),
                                  ))
                              .toList(),
                          onChanged: (newSpeed) {
                            if (newSpeed != null) {
                              setModalState(() {
                                playbackSpeedNotifier.value = newSpeed;
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // Pagination controls
  // ===========================================================================

  /// Builds number + first/prev/next/last pagination controls.
  Widget buildPaginationControls() {
    const maxButtonsToShow = 5;

    if (totalPages <= 1) return const SizedBox();

    List<Widget> buttons = [];

    void addPageButton(int pageIndex) {
      buttons.add(
        ElevatedButton(
          onPressed: () => _onPageChanged(pageIndex),
          style: ElevatedButton.styleFrom(
            backgroundColor: currentPage == pageIndex
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          child: Text("${pageIndex + 1}"),
        ),
      );
    }

    // First and Previous
    if (currentPage > 0) {
      buttons.add(IconButton(
        icon: const Icon(Icons.first_page),
        onPressed: () => _onPageChanged(0),
      ));
      buttons.add(IconButton(
        icon: const Icon(Icons.chevron_left),
        onPressed: () => _onPageChanged(currentPage - 1),
      ));
    }

    // Page number buttons (with ellipsis)
    int start = (currentPage - 2).clamp(0, totalPages - maxButtonsToShow);
    int end = (start + maxButtonsToShow).clamp(0, totalPages);

    if (start > 0) {
      addPageButton(0);
      buttons.add(const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Text("..."),
      ));
    }

    for (int i = start; i < end; i++) {
      addPageButton(i);
    }

    if (end < totalPages) {
      buttons.add(const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Text("..."),
      ));
      addPageButton(totalPages - 1);
    }

    // Next and Last
    if (currentPage < totalPages - 1) {
      buttons.add(IconButton(
        icon: const Icon(Icons.chevron_right),
        onPressed: () => _onPageChanged(currentPage + 1),
      ));
      buttons.add(IconButton(
        icon: const Icon(Icons.last_page),
        onPressed: () => _onPageChanged(totalPages - 1),
      ));
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 4,
      children: buttons,
    );
  }

  // ===========================================================================
  // Table headers
  // ===========================================================================

  /// Sortable header used for fields that support sorting.
  Widget _buildSortableHeader(String label, String fieldKey) {
    final isActive = sortField == fieldKey;
    IconData icon;

    if (!isActive) {
      icon = Icons.unfold_more;
    } else {
      icon = sortAscending ? Icons.arrow_upward : Icons.arrow_downward;
    }

    return Expanded(
      child: InkWell(
        onTap: () => _onSortChanged(fieldKey),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isActive ? Theme.of(context).colorScheme.primary : null,
              ),
            ),
            const SizedBox(width: 4),
            Icon(icon,
                size: 16,
                color: isActive ? Theme.of(context).colorScheme.primary : null),
          ],
        ),
      ),
    );
  }

  /// Plain header used for non-sortable fields.
  Widget _buildPlainHeader(String label) {
    return Expanded(
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  // ===========================================================================
  // Drawer control
  // ===========================================================================

  bool isDrawerOpen = false;

  void toggleDrawer() {
    setState(() {
      isDrawerOpen = !isDrawerOpen;
    });
  }

  // ===========================================================================
  // Build
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Crossing Entries'),
        actions: [
          Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.filter_alt_outlined),
              onPressed: toggleDrawer,
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              const Divider(),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: FractionallySizedBox(
                  widthFactor: 0.9,
                  child: Row(
                    children: [
                      _buildSortableHeader("Date & Time", "timestamp"),
                      _buildPlainHeader("Status"),
                      _buildSortableHeader("Duration", "stop_duration"),
                      _buildSortableHeader("Distance", "stop_distance"),
                      _buildPlainHeader("License Plate"),
                      _buildPlainHeader("Camera"),
                      _buildPlainHeader("Video"),
                    ],
                  ),
                ),
              ),
              if (isLoading)
                const Expanded(
                    child: Center(child: CircularProgressIndicator()))
              else
                Expanded(
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: 0.9,
                      child: allEvents.isEmpty
                          ? const Center(
                              child: Text(
                                'No results found.',
                                style:
                                    TextStyle(fontSize: 16, color: Colors.grey),
                              ),
                            )
                          : ListView.builder(
                              itemCount: allEvents.length,
                              itemBuilder: (context, index) {
                                final event = allEvents[
                                    index];
                                final isSelected = selectedIndex == index;
                                final isWatched =
                                    watchedIndices.contains(index);

                                return Container(
                                  color: isSelected
                                      ? Colors.blue.shade50
                                      : isWatched
                                          ? Colors.grey.shade100
                                          : null,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16.0, vertical: 10.0),
                                    child: Row(
                                      children: [
                                        Expanded(
                                            child: Text(
                                                "${event.date} ${event.time}")),
                                        Expanded(
                                          child: Container(
                                            alignment: Alignment.center,
                                            child: Icon(
                                              event.stopped
                                                  ? Icons.check_circle
                                                  : Icons.cancel,
                                              color: event.stopped
                                                  ? Colors.green
                                                  : Colors.red,
                                              size: 20,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                            child:
                                                Text("${event.stopDuration}s")),
                                        Expanded(
                                            child:
                                                Text("${event.stopDistance}m")),
                                        Expanded(
                                            child: Text(
                                                event.licensePlate ?? "N/A")),
                                        Expanded(child: Text(event.cameraId)),
                                        Expanded(
                                          child: Center(
                                            child: event.hasVideo
                                                ? IconButton(
                                                    icon: const Icon(
                                                        Icons.play_circle_fill),
                                                    color: Colors.blue,
                                                    onPressed: () =>
                                                        _showVideoPopup(
                                                            context, index),
                                                  )
                                                : const Icon(Icons.block,
                                                    color: Colors.grey),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              if (!isLoading) buildPaginationControls(),
              Padding(
                padding: const EdgeInsets.only(top: 4.0),
                child: Text(
                  "Showing ${currentPage * pageSize + 1}-${(currentPage * pageSize + allEvents.length).clamp(0, totalItems)} of $totalItems",
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),

          // Right-side drawer (no scrim)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            top: 0,
            bottom: 0,
            right: isDrawerOpen ? 0 : -500,
            // Drawer width
            child: Material(
              elevation: 8,
              child: Container(
                width: 500,
                color: Colors.white,
                child: SafeArea(
                  child: FilterSection(
                    licenseQuery: licenseQuery,
                    selectedCameras: selectedCameras,
                    minStopDuration: minStopDuration,
                    onlyAfterLine: onlyAfterLine,
                    onlyRushHour: onlyRushHour,
                    filterStopped: filterStopped,
                    filterNotStopped: filterNotStopped,
                    filterDistanceOver2m: filterDistanceOver2m,
                    filterPlateRecognized: filterPlateRecognized,
                    filterMissingVideo: filterMissingVideo,
                    startDate: startDate,
                    endDate: endDate,
                    startTime: startTime,
                    endTime: endTime,
                    onLicenseQueryChanged: (val) =>
                        _onFilterChanged(() => licenseQuery = val),
                    onCameraToggle: (cam, val) => _onFilterChanged(() {
                      val
                          ? selectedCameras.add(cam)
                          : selectedCameras.remove(cam);
                    }),
                    onStopDurationChanged: (val) =>
                        _onFilterChanged(() => minStopDuration = val),
                    onAfterLineChanged: (val) =>
                        _onFilterChanged(() => onlyAfterLine = val),
                    onRushHourChanged: (val) =>
                        _onFilterChanged(() => onlyRushHour = val),
                    onStoppedChanged: (val) => _onFilterChanged(() {
                      filterStopped = val;
                      if (val) filterNotStopped = false;
                    }),
                    onNotStoppedChanged: (val) => _onFilterChanged(() {
                      filterNotStopped = val;
                      if (val) filterStopped = false;
                    }),
                    onDistanceOver2Changed: (val) =>
                        _onFilterChanged(() => filterDistanceOver2m = val),
                    onPlateRecognizedChanged: (val) =>
                        _onFilterChanged(() => filterPlateRecognized = val),
                    onMissingVideoChanged: (val) =>
                        _onFilterChanged(() => filterMissingVideo = val),
                    onStartDateChanged: (val) =>
                        _onFilterChanged(() => startDate = val),
                    onEndDateChanged: (val) =>
                        _onFilterChanged(() => endDate = val),
                    onStartTimeChanged: (val) =>
                        _onFilterChanged(() => startTime = val),
                    onEndTimeChanged: (val) =>
                        _onFilterChanged(() => endTime = val),
                    onResetDateFilter: () => _onFilterChanged(() {
                      startDate = null;
                      endDate = null;
                    }),
                    onResetTimeFilter: () => _onFilterChanged(() {
                      startTime = null;
                      endTime = null;
                    }),
                    onResetAllFilters: () => _onFilterChanged(() {
                      licenseQuery = '';
                      selectedCameras.clear();
                      minStopDuration = 0;
                      onlyAfterLine = false;
                      onlyRushHour = false;
                      filterStopped = false;
                      filterNotStopped = false;
                      filterDistanceOver2m = false;
                      filterPlateRecognized = false;
                      filterMissingVideo = false;
                      startDate = null;
                      endDate = null;
                      startTime = null;
                      endTime = null;
                    }),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
