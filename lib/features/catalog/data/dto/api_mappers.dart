import '../../domain/models/category.dart';
import '../../domain/models/home_group.dart';
import '../../domain/models/video.dart';
import '../../../playback/domain/models/transcode.dart';

String _string(Object? value) => value?.toString() ?? '';
String? _nullableString(Object? value) {
  final result = _string(value).trim();
  return result.isEmpty ? null : result;
}

int? _integer(Object? value) =>
    value is int ? value : int.tryParse(_string(value));
double? _decimal(Object? value) =>
    value is num ? value.toDouble() : double.tryParse(_string(value));
double? _firstPositiveDecimal(Iterable<Object?> values) {
  for (final value in values) {
    final parsed = _decimal(value);
    if (parsed != null && parsed > 0) return parsed;
  }
  return null;
}

Uri? _uri(Object? value) => Uri.tryParse(_string(value)).takeIfAbsolute();
Duration? _duration(Object? value) {
  final seconds = _decimal(value);
  return seconds == null
      ? null
      : Duration(milliseconds: (seconds * 1000).round());
}

Duration? _timestamp(Object? value) {
  final text = _string(value).trim();
  if (text.isEmpty) return null;
  final numeric = double.tryParse(text);
  if (numeric != null) {
    return Duration(milliseconds: (numeric * 1000).round());
  }
  final parts = text.split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  final seconds = double.tryParse(parts.last.replaceAll(',', '.'));
  final minutes = int.tryParse(parts[parts.length - 2]);
  final hours = parts.length == 3 ? int.tryParse(parts.first) : 0;
  if (seconds == null || minutes == null || hours == null) return null;
  return Duration(
    hours: hours,
    minutes: minutes,
    milliseconds: (seconds * 1000).round(),
  );
}

bool? _boolean(Object? value) => switch (value) {
  bool result => result,
  1 || '1' || 'true' => true,
  0 || '0' || 'false' => false,
  _ => null,
};
List<Object?> _list(Object? value) => value is List ? value : const [];
Map<String, Object?> _map(Object? value) =>
    value is Map ? value.cast<String, Object?>() : const {};

extension on Uri? {
  Uri? takeIfAbsolute() => this?.isAbsolute == true ? this : null;
}

Category categoryFromJson(Map<String, Object?> json) => Category(
  id: _string(json['nb']),
  arabicTitle: _string(json['ar_title']),
  englishTitle: _string(json['en_title']),
  description: _nullableString(json['description']),
  imageUrl: _uri(json['imgObjUrl']),
  thumbnailUrl: _uri(json['imgMediumThumbObjUrl'] ?? json['imgThumbObjUrl']),
);

Video videoFromJson(Map<String, Object?> json) {
  final creditKeys = ['directorsInfo', 'actorsInfo', 'writersInfo'];
  final kind = _integer(json['kind']);
  return Video(
    id: _string(json['nb']),
    arabicTitle: _string(json['ar_title']),
    englishTitle: _string(json['en_title']),
    arabicDescription: _nullableString(json['ar_content']),
    englishDescription: _nullableString(json['en_content']),
    imageUrl: _uri(json['imgObjUrl']),
    thumbnailUrl: _uri(json['imgMediumThumbObjUrl'] ?? json['imgThumbObjUrl']),
    trailerUrl: _uri(json['trailer']),
    year: _integer(json['year']),
    kind: kind,
    season: _integer(json['season']),
    episodeNumber: _integer(json['episodeNummer']),
    duration: _duration(json['duration']),
    rating: _firstPositiveDecimal([json['stars'], json['rate']]),
    contentRatingId: _nullableString(
      kind == 2 ? json['seriesRating'] : json['filmRating'],
    ),
    rootSeriesId: _nullableString(json['rootSeries']),
    showComments: _boolean(json['showComments']),
    categories: _list(json['categories'])
        .map(_map)
        .map(
          (item) => VideoCategory(
            _string(item['ar_title']),
            _string(item['en_title']),
          ),
        )
        .toList(growable: false),
    credits: creditKeys
        .expand((key) => _list(json[key]))
        .map(_map)
        .map(
          (item) => StaffCredit(
            id: _string(item['nb']),
            name: _string(item['name']),
            role: _integer(item['role']),
          ),
        )
        .toList(growable: false),
    translations: _list(json['translations'])
        .map(_map)
        .where((item) => _uri(item['file']) != null)
        .map(
          (item) => SubtitleTrack(
            name: _string(item['name']),
            language: _string(item['type']),
            extension: _string(item['extention']),
            url: _uri(item['file'])!,
          ),
        )
        .toList(growable: false),
    introSegments: _list(json['introSkipping'])
        .map(_map)
        .where(
          (item) =>
              _timestamp(item['start']) != null &&
              _timestamp(item['end']) != null &&
              _timestamp(item['end'])! > _timestamp(item['start'])!,
        )
        .map(
          (item) => IntroSegment(
            start: _timestamp(item['start'])!,
            end: _timestamp(item['end'])!,
          ),
        )
        .toList(growable: false),
  );
}

HomeGroup homeGroupFromJson(Map<String, Object?> json) => HomeGroup(
  id: _string(json['groupsID']),
  title: _string(json['title']),
  hasPagination: _integer(json['hasPagination']) == 1,
  videos: _list(
    json['content'],
  ).map(_map).map(videoFromJson).toList(growable: false),
);

Transcode transcodeFromJson(Map<String, Object?> json) => Transcode(
  name: _string(json['name']),
  resolution: _string(json['resolution']),
  container: _string(json['container']),
  fileName: _string(json['transcoddedFileName']),
  url:
      _uri(json['videoUrl']) ??
      (throw const FormatException('Invalid videoUrl')),
);
