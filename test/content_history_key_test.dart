import 'package:cinema_clone/features/catalog/domain/models/video.dart';
import 'package:cinema_clone/features/history/domain/content_history_key.dart';
import 'package:flutter_test/flutter_test.dart';

Video video({
  required String id,
  required String englishTitle,
  int kind = 2,
  String? rootSeriesId,
}) => Video(
  id: id,
  arabicTitle: '',
  englishTitle: englishTitle,
  kind: kind,
  rootSeriesId: rootSeriesId,
);

void main() {
  test('episodes and seasons of the same series share one history key', () {
    final firstSeason = video(
      id: 'episode-1',
      englishTitle: 'Ling   Cage',
      rootSeriesId: 'season-1-root',
    );
    final secondSeason = video(
      id: 'episode-22',
      englishTitle: ' ling cage ',
      rootSeriesId: 'season-2-root',
    );

    expect(contentHistoryKey(firstSeason), contentHistoryKey(secondSeason));
  });

  test('different movies always keep independent history entries', () {
    final first = video(id: '1', englishTitle: 'Movie', kind: 1);
    final second = video(id: '2', englishTitle: 'Movie', kind: 1);

    expect(contentHistoryKey(first), isNot(contentHistoryKey(second)));
  });
}
