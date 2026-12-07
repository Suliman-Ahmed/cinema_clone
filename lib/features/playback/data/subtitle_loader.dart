import 'package:dio/dio.dart';

import '../../catalog/domain/models/video.dart';
import '../domain/models/subtitle_cue.dart';

final class SubtitleLoader {
  SubtitleLoader([Dio? dio]) : _dio = dio ?? Dio();
  final Dio _dio;

  Future<List<SubtitleCue>> load(SubtitleTrack track) async {
    final response = await _dio.get<String>(
      track.url.toString(),
      options: Options(responseType: ResponseType.plain),
    );
    return parseSubtitles(response.data ?? '');
  }
}
