final class WatchProgress {
  const WatchProgress({
    required this.videoId,
    required this.position,
    required this.duration,
    required this.updatedAt,
  });
  final String videoId;
  final Duration position;
  final Duration duration;
  final DateTime updatedAt;

  double get fraction => duration.inMilliseconds <= 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0, 1);

  Map<String, Object> toJson() => {
    'videoId': videoId,
    'positionMs': position.inMilliseconds,
    'durationMs': duration.inMilliseconds,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory WatchProgress.fromJson(Map<String, Object?> json) => WatchProgress(
    videoId: json['videoId']! as String,
    position: Duration(milliseconds: (json['positionMs'] as num).toInt()),
    duration: Duration(milliseconds: (json['durationMs'] as num).toInt()),
    updatedAt: DateTime.parse(json['updatedAt']! as String),
  );
}
