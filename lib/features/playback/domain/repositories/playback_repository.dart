import '../models/transcode.dart';

abstract interface class PlaybackRepository {
  Future<List<Transcode>> getTranscodes(String videoId);
}
