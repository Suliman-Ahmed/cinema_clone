import 'package:cinema_clone/features/history/data/repositories/local_watch_history_repository.dart';
import 'package:cinema_clone/features/history/domain/models/watch_progress.dart';
import 'package:flutter_test/flutter_test.dart';

final class MemoryStore implements StringListStore {
  final Map<String, List<String>> values = {};
  @override
  Future<List<String>> read(String key) async => values[key] ?? const [];
  @override
  Future<void> write(String key, List<String> value) async =>
      values[key] = value;
}

void main() {
  test('history is local, deduplicated, and sorted by most recent', () async {
    final repository = LocalWatchHistoryRepository(MemoryStore());
    final old = DateTime.utc(2026, 1, 1);
    await repository.saveProgress(
      WatchProgress(
        videoId: 'a',
        position: const Duration(minutes: 2),
        duration: const Duration(minutes: 10),
        updatedAt: old,
      ),
    );
    await repository.saveProgress(
      WatchProgress(
        videoId: 'b',
        position: const Duration(minutes: 4),
        duration: const Duration(minutes: 10),
        updatedAt: old.add(const Duration(days: 1)),
      ),
    );
    await repository.saveProgress(
      WatchProgress(
        videoId: 'a',
        position: const Duration(minutes: 9, seconds: 40),
        duration: const Duration(minutes: 10),
        updatedAt: old.add(const Duration(days: 2)),
      ),
    );

    expect((await repository.getHistory()).map((item) => item.videoId), [
      'a',
      'b',
    ]);
    expect(
      (await repository.getContinueWatching()).map((item) => item.videoId),
      ['b'],
    );
  });

  test('90 percent is complete but remains in watch history', () async {
    final repository = LocalWatchHistoryRepository(MemoryStore());
    await repository.saveProgress(
      WatchProgress(
        videoId: 'complete',
        position: const Duration(minutes: 9),
        duration: const Duration(minutes: 10),
        updatedAt: DateTime.utc(2026, 1, 1),
      ),
    );

    expect(await repository.getContinueWatching(), isEmpty);
    expect((await repository.getHistory()).single.videoId, 'complete');
  });
}
