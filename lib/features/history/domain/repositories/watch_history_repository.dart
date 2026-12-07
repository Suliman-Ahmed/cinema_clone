import '../models/watch_progress.dart';

abstract interface class WatchHistoryRepository {
  Future<List<WatchProgress>> getHistory();
  Future<List<WatchProgress>> getContinueWatching();
  Future<void> saveProgress(WatchProgress progress);
  Future<void> remove(String videoId);
  Future<void> clear();
}
