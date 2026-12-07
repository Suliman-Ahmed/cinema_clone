import '../../../../core/network/api_exception.dart';
import '../../../../core/network/cinemana_api_client.dart';
import '../../domain/models/category.dart';
import '../../domain/models/home_group.dart';
import '../../domain/models/video.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../dto/api_mappers.dart';

final class ApiCatalogRepository implements CatalogRepository {
  const ApiCatalogRepository(this._client);
  final CinemanaApiClient _client;

  Map<String, Object?> _map(Object? value) {
    if (value is Map) return value.cast<String, Object?>();
    throw const ApiFormatException('Expected a JSON object');
  }

  List<Map<String, Object?>> _list(Object? value) {
    if (value is! List) throw const ApiFormatException('Expected a JSON list');
    return value.map(_map).toList(growable: false);
  }

  @override
  Future<List<Category>> getCategories({bool refresh = false}) async => _list(
    await _client.get('categories', cache: !refresh),
  ).map(categoryFromJson).toList(growable: false);

  @override
  Future<List<Video>> getBanners({String parentalLevel = '1'}) async =>
      _videos(await _client.get('banner/level/$parentalLevel'));

  @override
  Future<List<Video>> getNewVideos({String parentalLevel = '1'}) async =>
      _videos(
        await _client.get('newlyVideosItems/level/$parentalLevel/offset/12/'),
      );

  @override
  Future<List<HomeGroup>> getHomeGroups({
    String language = 'ar',
    String parentalLevel = '1',
  }) async {
    final body = _map(
      await _client.get('videoGroups/lang/$language/level/$parentalLevel'),
    );
    return _list(body['groups']).map(homeGroupFromJson).toList(growable: false);
  }

  @override
  Future<List<Video>> getVideos(VideoQuery query) async => _videos(
    await _client.get(
      'video/V/2',
      queryParameters: {
        'categoryNb': query.categoryId,
        'videoKind': query.videoKind,
        'langNb': query.languageId,
        'itemsPerPage': query.itemsPerPage.toString(),
        'pageNumber': query.page.toString(),
        'level': query.parentalLevel,
        'sortParam': query.sort,
      },
    ),
  );

  @override
  Future<List<Video>> getGroupPage({
    required String groupId,
    required int page,
    String parentalLevel = '1',
    int itemsPerPage = 12,
  }) async => _videos(
    await _client.get(
      'videoListPagination',
      queryParameters: {
        'groupID': groupId,
        'level': parentalLevel,
        'itemsPerPage': itemsPerPage.toString(),
        'page': page,
      },
    ),
  );

  @override
  Future<List<Video>> search(SearchQuery query) async {
    if (query.type == null) {
      final results = await Future.wait([
        _search(query, ContentType.movies),
        _search(query, ContentType.series),
      ]);
      return _interleaveUnique(results[0], results[1]);
    }
    return _search(query, query.type!);
  }

  Future<List<Video>> _search(SearchQuery query, ContentType type) async {
    final parameters = <String, Object?>{
      'videoTitle': query.videoTitle?.trim(),
      'staffTitle': query.staffTitle?.trim(),
      'type': type.name,
      'year': query.fromYear == null
          ? null
          : '${query.fromYear},${query.toYear}',
      'category_id': query.categoryId,
      'star': query.minimumStars == 0 ? null : query.minimumStars,
      'page': query.page,
      'level': query.parentalLevel,
    }..removeWhere((_, value) => value == null || value == '');
    return _videos(
      await _client.get('AdvancedSearch', queryParameters: parameters),
    );
  }

  List<Video> _interleaveUnique(List<Video> movies, List<Video> series) {
    final result = <Video>[];
    final seen = <String>{};
    final length = movies.length > series.length
        ? movies.length
        : series.length;
    for (var index = 0; index < length; index++) {
      if (index < movies.length && seen.add(movies[index].id)) {
        result.add(movies[index]);
      }
      if (index < series.length && seen.add(series[index].id)) {
        result.add(series[index]);
      }
    }
    return result;
  }

  @override
  Future<Video> getVideo(String id, {bool refresh = false}) async =>
      videoFromJson(
        _map(await _client.get('allVideoInfo/id/$id', cache: !refresh)),
      );

  @override
  Future<List<Video>> getSeason(String rootEpisodeId) async {
    final videos = _videos(await _client.get('videoSeason/id/$rootEpisodeId'));
    return [...videos]
      ..sort((a, b) => (a.episodeNumber ?? 0).compareTo(b.episodeNumber ?? 0));
  }

  List<Video> _videos(Object? body) =>
      _list(body).map(videoFromJson).toList(growable: false);
}
