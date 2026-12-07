import 'package:cinema_clone/features/catalog/domain/models/video.dart';
import 'package:cinema_clone/features/details/domain/season_group.dart';
import 'package:flutter_test/flutter_test.dart';

Video episode(String id, int season, int number) => Video(
  id: id,
  arabicTitle: 'حلقة $number',
  englishTitle: 'Episode $number',
  season: season,
  episodeNumber: number,
);

void main() {
  test('groups seasons, removes duplicate IDs, and sorts numerically', () {
    final groups = groupEpisodesBySeason([
      episode('s2e10', 2, 10),
      episode('s1e3', 1, 3),
      episode('s2e2', 2, 2),
      episode('s1e1', 1, 1),
      episode('s1e3', 1, 3),
    ]);

    expect(groups.map((item) => item.seasonNumber), [1, 2]);
    expect(groups[0].episodes.map((item) => item.episodeNumber), [1, 3]);
    expect(groups[1].episodes.map((item) => item.episodeNumber), [2, 10]);
  });
}
