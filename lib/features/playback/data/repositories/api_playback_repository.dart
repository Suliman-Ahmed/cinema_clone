import '../../../../core/network/api_exception.dart';
import '../../../../core/network/cinemana_api_client.dart';
import '../../../catalog/data/dto/api_mappers.dart';
import '../../domain/models/transcode.dart';
import '../../domain/repositories/playback_repository.dart';

final class ApiPlaybackRepository implements PlaybackRepository {
  const ApiPlaybackRepository(this._client);
  final CinemanaApiClient _client;

  @override
  Future<List<Transcode>> getTranscodes(String videoId) async {
    final body = await _client.get(
      'transcoddedFiles/id/$videoId',
      cache: false,
    );
    if (body is! List) throw const ApiFormatException('Expected a JSON list');
    final result = body
        .whereType<Map>()
        .map((item) => transcodeFromJson(item.cast<String, Object?>()))
        .toList(growable: false);
    return [...result]
      ..sort((a, b) => a.verticalResolution.compareTo(b.verticalResolution));
  }
}
