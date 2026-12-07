final class Video {
  const Video({
    required this.id,
    required this.arabicTitle,
    required this.englishTitle,
    this.arabicDescription,
    this.englishDescription,
    this.imageUrl,
    this.thumbnailUrl,
    this.trailerUrl,
    this.year,
    this.kind,
    this.season,
    this.episodeNumber,
    this.duration,
    this.rating,
    this.contentRatingId,
    this.rootSeriesId,
    this.showComments,
    this.categories = const [],
    this.credits = const [],
    this.translations = const [],
    this.introSegments = const [],
  });

  final String id;
  final String arabicTitle;
  final String englishTitle;
  final String? arabicDescription;
  final String? englishDescription;
  final Uri? imageUrl;
  final Uri? thumbnailUrl;
  final Uri? trailerUrl;
  final int? year;
  final int? kind;
  final int? season;
  final int? episodeNumber;
  final Duration? duration;
  final double? rating;
  final String? contentRatingId;
  final String? rootSeriesId;
  final bool? showComments;
  final List<VideoCategory> categories;
  final List<StaffCredit> credits;
  final List<SubtitleTrack> translations;
  final List<IntroSegment> introSegments;

  String titleFor(String languageCode) =>
      languageCode == 'ar' && arabicTitle.isNotEmpty
      ? arabicTitle
      : englishTitle;
}

final class IntroSegment {
  const IntroSegment({required this.start, required this.end});
  final Duration start;
  final Duration end;
}

final class VideoCategory {
  const VideoCategory(this.arabicTitle, this.englishTitle);
  final String arabicTitle;
  final String englishTitle;
}

final class StaffCredit {
  const StaffCredit({required this.id, required this.name, required this.role});
  final String id;
  final String name;
  final int? role;
}

final class SubtitleTrack {
  const SubtitleTrack({
    required this.name,
    required this.language,
    required this.extension,
    required this.url,
  });
  final String name;
  final String language;
  final String extension;
  final Uri url;
}
