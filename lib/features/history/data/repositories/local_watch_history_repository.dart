import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/watch_progress.dart';
import '../../domain/repositories/watch_history_repository.dart';

abstract interface class StringListStore {
  Future<List<String>> read(String key);
  Future<void> write(String key, List<String> values);
}

final class SharedPreferencesStringListStore implements StringListStore {
  SharedPreferencesStringListStore([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();
  final SharedPreferencesAsync _preferences;

  @override
  Future<List<String>> read(String key) async =>
      await _preferences.getStringList(key) ?? const [];

  @override
  Future<void> write(String key, List<String> values) =>
      _preferences.setStringList(key, values);
}

final class LocalWatchHistoryRepository implements WatchHistoryRepository {
  const LocalWatchHistoryRepository(this._store);
  static const _key = 'watch_history_v1';
  final StringListStore _store;

  @override
  Future<List<WatchProgress>> getHistory() async {
    final entries = (await _store.read(_key))
        .map((item) => jsonDecode(item))
        .whereType<Map>()
        .map((item) => WatchProgress.fromJson(item.cast<String, Object?>()))
        .toList();
    entries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return entries;
  }

  @override
  Future<List<WatchProgress>> getContinueWatching() async =>
      (await getHistory())
          .where((item) => item.position > Duration.zero && item.fraction < .90)
          .toList(growable: false);

  @override
  Future<void> saveProgress(WatchProgress progress) async {
    final entries = await getHistory();
    entries.removeWhere((item) => item.videoId == progress.videoId);
    entries.insert(0, progress);
    await _save(entries.take(200));
  }

  @override
  Future<void> remove(String videoId) async =>
      _save((await getHistory()).where((item) => item.videoId != videoId));

  @override
  Future<void> clear() => _store.write(_key, const []);

  Future<void> _save(Iterable<WatchProgress> entries) => _store.write(
    _key,
    entries.map((item) => jsonEncode(item.toJson())).toList(growable: false),
  );
}
