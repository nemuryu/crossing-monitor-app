/// Represents a single vehicle detection/violation event.
///
/// Immutable data class created from raw Supabase vehicle and media rows.
class CarEvent {
  /// Vehicle database ID.
  final int id;

  /// Event date in `YYYY-MM-DD` format.
  final String date;

  /// Event time in `HH:MM` format.
  final String time;

  /// Camera/site identifier where the event was recorded.
  final String cameraId;

  /// Whether the vehicle actually stopped.
  final bool stopped;

  /// Stop duration in seconds.
  final double stopDuration;

  /// Stop distance in meters.
  final double stopDistance;

  /// Recognized license plate text, if available.
  final String? licensePlate;

  /// Whether a video is associated with this event.
  final bool hasVideo;

  /// Path to the event’s video file in storage, if present.
  final String? videoPath;

  CarEvent({
    required this.id,
    required this.date,
    required this.time,
    required this.cameraId,
    required this.stopped,
    required this.stopDuration,
    required this.stopDistance,
    this.licensePlate,
    required this.hasVideo,
    this.videoPath,
  });

  /// Constructs a [CarEvent] from Supabase query data.
  ///
  /// [vehicle] – Row from the `vehicles` table.
  /// [media] – Rows from the media table associated with this vehicle.
  factory CarEvent.fromJson(
    Map<String, dynamic> vehicle,
    List<Map<String, dynamic>> media,
  ) {
    final Map<String, dynamic> video = media.firstWhere(
      (m) => m['is_video'] == true && m['hidden'] == false,
      orElse: () => {}, // <-- returns empty map if not found
    );

    final bool hasVideo = video.isNotEmpty;
    final String? videoPath = hasVideo ? video['path'] : null;

    return CarEvent(
      id: vehicle['id'],
      date: vehicle['date']?.toString().substring(0, 10) ?? '',
      time: vehicle['time']?.toString().substring(0, 5) ?? '',
      cameraId: vehicle['site'] ?? 'Unknown',
      stopped: vehicle['stopped'] ?? false,
      stopDuration: (vehicle['stop_duration'] ?? 0).toDouble(),
      stopDistance: (vehicle['stop_distance'] ?? 0).toDouble(),
      licensePlate: vehicle['license_plate'],
      hasVideo: hasVideo,
      videoPath: videoPath,
    );
  }
}
