import '../models/category.dart';
import '../models/home_group.dart';
import '../models/video.dart';

enum ContentType { movies, series }

final class VideoQuery {
  const VideoQuery({
    this.categoryId = '0',
    this.videoKind = '1',
    this.languageId = '0',
    this.itemsPerPage = 12,
    this.page = 1,
    this.parentalLevel = '1',
    this.sort = 'desc',
  });
  final String categoryId;
  final String videoKind;
  final String languageId;
  final int itemsPerPage;
  final int page;
  final String parentalLevel;
  final String sort;
}

final class SearchQuery {
  const SearchQuery({
    this.videoTitle,
    this.staffTitle,
    this.type,
    this.fromYear,
    this.toYear,
    this.categoryId,
    this.minimumStars,
    this.page = 0,
    this.parentalLevel = '1',
  }) : assert((fromYear == null) == (toYear == null));
  final String? videoTitle;
  final String? staffTitle;
  final ContentType? type;
  final int? fromYear;
  final int? toYear;
  final String? categoryId;
  final int? minimumStars;
  final int page;
  final String parentalLevel;
}

abstract interface class CatalogRepository {
  Future<List<Category>> getCategories({bool refresh = false});
  Future<List<Video>> getBanners({String parentalLevel = '1'});
  Future<List<Video>> getNewVideos({String parentalLevel = '1'});
  Future<List<HomeGroup>> getHomeGroups({
    String language = 'ar',
    String parentalLevel = '1',
  });
  Future<List<Video>> getVideos(VideoQuery query);
  Future<List<Video>> getGroupPage({
    required String groupId,
    required int page,
    String parentalLevel = '1',
    int itemsPerPage = 12,
  });
  Future<List<Video>> search(SearchQuery query);
  Future<Video> getVideo(String id, {bool refresh = false});
  Future<List<Video>> getSeason(String rootEpisodeId);
}
