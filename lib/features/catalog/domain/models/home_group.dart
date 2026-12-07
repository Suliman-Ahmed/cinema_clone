import 'video.dart';

final class HomeGroup {
  const HomeGroup({
    required this.id,
    required this.title,
    required this.hasPagination,
    required this.videos,
  });
  final String id;
  final String title;
  final bool hasPagination;
  final List<Video> videos;
}
