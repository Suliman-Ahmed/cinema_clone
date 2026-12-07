import '../core/network/cinemana_api_client.dart';
import '../features/catalog/data/repositories/api_catalog_repository.dart';
import '../features/catalog/domain/repositories/catalog_repository.dart';
import '../features/history/data/repositories/local_watch_history_repository.dart';
import '../features/history/domain/repositories/watch_history_repository.dart';
import '../features/playback/data/repositories/api_playback_repository.dart';
import '../features/playback/domain/repositories/playback_repository.dart';

final class AppDependencies {
  const AppDependencies({
    required this.catalog,
    required this.playback,
    required this.watchHistory,
  });

  factory AppDependencies.create() {
    final client = CinemanaApiClient();
    return AppDependencies(
      catalog: ApiCatalogRepository(client),
      playback: ApiPlaybackRepository(client),
      watchHistory: LocalWatchHistoryRepository(
        SharedPreferencesStringListStore(),
      ),
    );
  }

  final CatalogRepository catalog;
  final PlaybackRepository playback;
  final WatchHistoryRepository watchHistory;
}
