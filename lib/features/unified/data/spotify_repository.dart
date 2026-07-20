import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/features/unified/domain/spotify_now_playing_model.dart';

/// Talks to the backend's Spotify mini-player endpoints
/// (`backend/routers/spotify_auth.py`). Playback control is only ever a
/// pause/resume/skip on the user's own already-authorized account — no
/// credentials pass through this client, the backend holds the OAuth token.
class SpotifyRepository {
  Future<SpotifyStatus> getNowPlaying() async {
    final r = await ApiService.instance.get('/spotify/now-playing');
    return SpotifyStatus.fromJson(r.data as Map<String, dynamic>);
  }

  Future<void> connect() => ApiService.instance.post('/spotify/connect');
  Future<void> pause() => ApiService.instance.post('/spotify/pause');
  Future<void> resume() => ApiService.instance.post('/spotify/resume');
  Future<void> next() => ApiService.instance.post('/spotify/next');
  Future<void> previous() => ApiService.instance.post('/spotify/previous');
}
