import 'package:cinema_clone/features/catalog/data/dto/api_mappers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('video mapper tolerates mixed server primitive types', () {
    final video = videoFromJson({
      'nb': 42,
      'ar_title': 'عنوان',
      'en_title': 'Title',
      'year': '2026',
      'episodeNummer': 3,
      'duration': '90.5',
      'showComments': 'true',
      'list_sort_order': '2',
    });

    expect(video.id, '42');
    expect(video.year, 2026);
    expect(video.episodeNumber, 3);
    expect(video.duration, const Duration(milliseconds: 90500));
    expect(video.showComments, isTrue);
  });

  test('transcode mapper preserves misspelled upstream key', () {
    final transcode = transcodeFromJson({
      'name': 'mp4-720',
      'resolution': '720p',
      'container': 'mp4',
      'transcoddedFileName': 'movie.mp4',
      'videoUrl': 'https://cdn.example/movie.mp4',
    });

    expect(transcode.fileName, 'movie.mp4');
    expect(transcode.verticalResolution, 720);
  });

  test('uses stars as score and keeps seriesRating as content rating', () {
    final video = videoFromJson({
      'nb': 'series-1',
      'ar_title': 'مسلسل',
      'en_title': 'Series',
      'kind': '2',
      'stars': '8.5',
      'rate': '0',
      'filmRating': '1',
      'seriesRating': '6',
      'trailer': 'https://www.youtube.com/watch?v=bK_Y5LjSJ-Y',
    });

    expect(video.rating, 8.5);
    expect(video.contentRatingId, '6');
    expect(
      video.trailerUrl,
      Uri.parse('https://www.youtube.com/watch?v=bK_Y5LjSJ-Y'),
    );
  });
}
