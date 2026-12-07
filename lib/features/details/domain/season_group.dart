import '../../catalog/domain/models/video.dart';

final class SeasonGroup {
  const SeasonGroup({required this.seasonNumber, required this.episodes});
  final int seasonNumber;
  final List<Video> episodes;
}

List<SeasonGroup> groupEpisodesBySeason(Iterable<Video> episodes) {
  final grouped = <int, Map<String, Video>>{};
  for (final episode in episodes) {
    final season = episode.season ?? 1;
    grouped.putIfAbsent(season, () => <String, Video>{})[episode.id] = episode;
  }

  final seasons = grouped.entries.map((entry) {
    final sorted = entry.value.values.toList()
      ..sort((a, b) {
        final aNumber = a.episodeNumber ?? 1 << 30;
        final bNumber = b.episodeNumber ?? 1 << 30;
        final byNumber = aNumber.compareTo(bNumber);
        return byNumber != 0 ? byNumber : a.id.compareTo(b.id);
      });
    return SeasonGroup(seasonNumber: entry.key, episodes: sorted);
  }).toList()..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));
  return seasons;
}
