/// Currently playing/paused Spotify track, as reported by
/// `GET /spotify/now-playing`.
class SpotifyNowPlaying {
  final bool isPlaying;
  final String track;
  final String artist;
  final String? albumArtUrl;
  final int progressMs;
  final int durationMs;

  const SpotifyNowPlaying({
    required this.isPlaying,
    required this.track,
    required this.artist,
    required this.albumArtUrl,
    required this.progressMs,
    required this.durationMs,
  });

  factory SpotifyNowPlaying.fromJson(Map<String, dynamic> json) =>
      SpotifyNowPlaying(
        isPlaying: json['is_playing'] as bool? ?? false,
        track: json['track'] as String? ?? '',
        artist: json['artist'] as String? ?? '',
        albumArtUrl: json['album_art_url'] as String?,
        progressMs: (json['progress_ms'] as num?)?.toInt() ?? 0,
        durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
      );

  double get progress =>
      durationMs > 0 ? (progressMs / durationMs).clamp(0.0, 1.0) : 0.0;
}

/// Full response shape from `/spotify/now-playing` — separates "not
/// connected at all" from "connected but nothing currently playing".
class SpotifyStatus {
  final bool authorized;
  final SpotifyNowPlaying? playing;

  const SpotifyStatus({required this.authorized, required this.playing});

  factory SpotifyStatus.fromJson(Map<String, dynamic> json) => SpotifyStatus(
    authorized: json['authorized'] as bool? ?? false,
    playing: json['playing'] != null
        ? SpotifyNowPlaying.fromJson(json['playing'] as Map<String, dynamic>)
        : null,
  );

  static const disconnected = SpotifyStatus(authorized: false, playing: null);
}
