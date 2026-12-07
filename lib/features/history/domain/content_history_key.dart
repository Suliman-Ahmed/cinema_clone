import '../../catalog/domain/models/video.dart';

String contentHistoryKey(Video video) {
  if (video.kind != 2) return 'video:${video.id}';

  final title = video.englishTitle.trim().isNotEmpty
      ? video.englishTitle
      : video.arabicTitle;
  final normalizedTitle = title
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (normalizedTitle.isNotEmpty) return 'series:$normalizedTitle';

  final rootId = video.rootSeriesId;
  return 'series:${rootId != null && rootId != '0' ? rootId : video.id}';
}
