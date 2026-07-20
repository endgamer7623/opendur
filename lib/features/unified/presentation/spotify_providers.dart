import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/features/unified/data/spotify_repository.dart';
import 'package:opendur/features/unified/domain/spotify_now_playing_model.dart';

const _pollInterval = Duration(seconds: 3);

final spotifyRepositoryProvider = Provider<SpotifyRepository>((ref) {
  return SpotifyRepository();
});

/// Polls now-playing every 3s while the mini player is on screen. Yields
/// [SpotifyStatus.disconnected] on a failed poll (backend unreachable)
/// rather than throwing — the widget just falls back to idle/DUR display.
final spotifyNowPlayingProvider = StreamProvider<SpotifyStatus>((ref) async* {
  final repo = ref.watch(spotifyRepositoryProvider);
  while (true) {
    try {
      yield await repo.getNowPlaying();
    } catch (_) {
      yield SpotifyStatus.disconnected;
    }
    await Future.delayed(_pollInterval);
  }
});
