import 'package:flutter/material.dart';

/// Sidebar filter drawer for narrowing vehicle results.
///
/// This widget is intentionally **stateless** and delegates all state changes
/// to the parent via callbacks.
class FilterSection extends StatelessWidget {
  final String licenseQuery;
  final List<String> selectedCameras;
  final double minStopDuration;
  final bool onlyAfterLine;
  final bool onlyRushHour;
  final bool filterStopped;
  final bool filterNotStopped;
  final bool filterDistanceOver2m;
  final bool filterPlateRecognized;
  final bool filterMissingVideo;
  final DateTime? startDate;
  final DateTime? endDate;
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;

  // Reset actions
  final VoidCallback onResetDateFilter;
  final VoidCallback onResetTimeFilter;
  final VoidCallback onResetAllFilters;

  // Change handlers
  final Function(DateTime?) onStartDateChanged;
  final Function(DateTime?) onEndDateChanged;
  final Function(TimeOfDay?) onStartTimeChanged;
  final Function(TimeOfDay?) onEndTimeChanged;
  final Function(String) onLicenseQueryChanged;
  final Function(String, bool) onCameraToggle;
  final Function(double) onStopDurationChanged;
  final Function(bool) onAfterLineChanged;
  final Function(bool) onRushHourChanged;
  final Function(bool) onStoppedChanged;
  final Function(bool) onNotStoppedChanged;
  final Function(bool) onDistanceOver2Changed;
  final Function(bool) onPlateRecognizedChanged;
  final Function(bool) onMissingVideoChanged;

  const FilterSection({
    super.key,
    // Change handlers
    required this.onStartDateChanged,
    required this.onEndDateChanged,
    required this.onStartTimeChanged,
    required this.onEndTimeChanged,
    required this.onLicenseQueryChanged,
    required this.onCameraToggle,
    required this.onStopDurationChanged,
    required this.onAfterLineChanged,
    required this.onRushHourChanged,
    required this.onStoppedChanged,
    required this.onNotStoppedChanged,
    required this.onDistanceOver2Changed,
    required this.onPlateRecognizedChanged,
    required this.onMissingVideoChanged,
    // Current filter values
    required this.licenseQuery,
    required this.selectedCameras,
    required this.minStopDuration,
    required this.onlyAfterLine,
    required this.onlyRushHour,
    required this.filterStopped,
    required this.filterNotStopped,
    required this.filterDistanceOver2m,
    required this.filterPlateRecognized,
    required this.filterMissingVideo,
    this.startDate,
    this.endDate,
    this.startTime,
    this.endTime,
    // Reset actions
    required this.onResetDateFilter,
    required this.onResetTimeFilter,
    required this.onResetAllFilters,
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // =========================
              // License Plate Query Input
              // =========================
              TextField(
                decoration: const InputDecoration(labelText: "License Plate"),
                onChanged: onLicenseQueryChanged,
              ),
              const SizedBox(height: 20),

              // ============
              // Date Pickers
              // ============
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: startDate ?? DateTime.now(),
                          firstDate: DateTime(2023),
                          lastDate: DateTime(2030),
                        );
                        onStartDateChanged(picked);
                      },
                      child: Text(
                          "Start: ${startDate?.toIso8601String().split("T")[0] ?? "Select"}"),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: endDate ?? DateTime.now(),
                          firstDate: DateTime(2023),
                          lastDate: DateTime(2030),
                        );
                        onEndDateChanged(picked);
                      },
                      child: Text(
                          "End: ${endDate?.toIso8601String().split("T")[0] ?? "Select"}"),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Reset Dates',
                    onPressed: onResetDateFilter,
                  ),
                ],
              ),

              // ============
              // Time Pickers
              // ============
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime:
                              startTime ?? const TimeOfDay(hour: 0, minute: 0),
                        );
                        onStartTimeChanged(picked);
                      },
                      child: Text(
                          "Start Time: ${startTime?.format(context) ?? "Select"}"),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime:
                              endTime ?? const TimeOfDay(hour: 23, minute: 59),
                        );
                        onEndTimeChanged(picked);
                      },
                      child: Text(
                          "End Time: ${endTime?.format(context) ?? "Select"}"),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Reset Time',
                    onPressed: onResetTimeFilter,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // =============
              // Camera Chips
              // =============
              Wrap(
                spacing: 10,
                children: ['Seewalchen', 'Straßwalchen'].map((cam) { // More sites addable (fetchable)
                  return FilterChip(
                    label: Text(cam),
                    selected: selectedCameras.contains(cam),
                    onSelected: (val) => onCameraToggle(cam, val),
                  );
                }).toList(),
              ),

              const SizedBox(height: 10),

              // ===================
              // Min Stop Duration UI
              // ===================
              Row(
                children: [
                  const Text("Min Stop Duration: "),
                  Expanded(
                    child: Slider(
                      value: minStopDuration,
                      min: 0,
                      max: 10,
                      divisions: 10,
                      label: "${minStopDuration.toStringAsFixed(1)} s",
                      onChanged: onStopDurationChanged,
                    ),
                  ),
                ],
              ),

              // ==========================
              // Binary Filters (checkboxes)
              // ==========================
              Row(
                children: [
                  Checkbox(
                    value: onlyAfterLine,
                    onChanged: (val) => onAfterLineChanged(val!),
                  ),
                  const Text("Only after line"),
                ],
              ),
              Row(
                children: [
                  Checkbox(
                    value: onlyRushHour,
                    onChanged: (val) => onRushHourChanged(val!),
                  ),
                  const Text("Rush hour only"),
                ],
              ),

              const SizedBox(height: 10),

              // ===========================
              // Quick Chips (mutually aware)
              // ===========================
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text("Stopped"),
                    selected: filterStopped,
                    onSelected: (val) {
                      onStoppedChanged(val);
                      if (val) onNotStoppedChanged(false);
                    },
                  ),
                  FilterChip(
                    label: const Text("Not Stopped"),
                    selected: filterNotStopped,
                    onSelected: (val) {
                      onNotStoppedChanged(val);
                      if (val) onStoppedChanged(false);
                    },
                  ),
                  FilterChip(
                    label: const Text("Distance > 2m"),
                    selected: filterDistanceOver2m,
                    onSelected: onDistanceOver2Changed,
                  ),
                  FilterChip(
                    label: const Text("Plate Recognized"),
                    selected: filterPlateRecognized,
                    onSelected: onPlateRecognizedChanged,
                  ),
                  FilterChip(
                    label: const Text("Missing Video"),
                    selected: filterMissingVideo,
                    onSelected: onMissingVideoChanged,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // =================
              // Reset All Filters
              // =================
              Center(
                child: ElevatedButton.icon(
                  onPressed: onResetAllFilters,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text("Reset All Filters"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
