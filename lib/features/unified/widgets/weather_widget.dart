import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';
import 'package:opendur/core/constants/app_colors.dart';

// ── Weather data model ────────────────────────────────────────────────────────

class _WeatherData {
  final String description;
  final int tempC;
  final int feelsLikeC;
  final int humidity;
  final String lottieUrl;
  final String emoji;

  const _WeatherData({
    required this.description,
    required this.tempC,
    required this.feelsLikeC,
    required this.humidity,
    required this.lottieUrl,
    required this.emoji,
  });
}

// ── Lottie URL map ────────────────────────────────────────────────────────────
// Uses Google Pixel Weather Lottie JSON animations via raw.githubusercontent.com.
// These are plain JSON files — compatible with Lottie.network().

const _lf =
    'https://raw.githubusercontent.com/mrdarrengriffin/google-weather-icons/main/sets/lottie/phone_portrait/';

String _lottieUrl(String desc) {
  final d = desc.toLowerCase();
  if (d.contains('sun') || d.contains('clear'))
    return '${_lf}clear_lm_phoneportrait.json';
  if (d.contains('partly')) return '${_lf}partlycloudy_lm_phoneportrait.json';
  if (d.contains('cloud')) return '${_lf}mostlycloudy_lm_phoneportrait.json';
  if (d.contains('overcast')) return '${_lf}cloudy_lm_phoneportrait.json';
  if (d.contains('drizzle')) return '${_lf}drizzle_phone.json';
  if (d.contains('rain')) return '${_lf}heavy_rain_phone.json';
  if (d.contains('thunder') || d.contains('storm'))
    return '${_lf}thunderstorm_lm_phoneportrait.json';
  if (d.contains('snow') || d.contains('blizzard'))
    return '${_lf}heavy_snow_phone.json';
  if (d.contains('fog') || d.contains('mist'))
    return '${_lf}haze_phone_day.json';
  return '${_lf}partlycloudy_lm_phoneportrait.json';
}

String _emoji(String desc) {
  final d = desc.toLowerCase();
  if (d.contains('sun') || d.contains('clear')) return '☀️';
  if (d.contains('partly') || d.contains('cloud')) return '⛅';
  if (d.contains('overcast')) return '☁️';
  if (d.contains('rain') || d.contains('drizzle')) return '🌧️';
  if (d.contains('thunder') || d.contains('storm')) return '⛈️';
  if (d.contains('snow') || d.contains('blizzard')) return '❄️';
  if (d.contains('fog') || d.contains('mist')) return '🌫️';
  return '🌤️';
}

// ── Provider ──────────────────────────────────────────────────────────────────

final weatherProvider = FutureProvider<_WeatherData>((ref) async {
  final response = await Dio().get<String>(
    'https://wttr.in/?format=j1',
    options: Options(
      responseType: ResponseType.plain,
      receiveTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 5),
      headers: {'User-Agent': 'curl/7.0'},
    ),
  );
  final data = jsonDecode(response.data ?? '{}') as Map<String, dynamic>;
  final current = (data['current_condition'] as List).first as Map;
  final desc =
      ((current['weatherDesc'] as List).first as Map)['value'] as String;

  return _WeatherData(
    description: desc,
    tempC: int.tryParse(current['temp_C'].toString()) ?? 0,
    feelsLikeC: int.tryParse(current['FeelsLikeC'].toString()) ?? 0,
    humidity: int.tryParse(current['humidity'].toString()) ?? 0,
    lottieUrl: _lottieUrl(desc),
    emoji: _emoji(desc),
  );
});

// ── Widget ────────────────────────────────────────────────────────────────────

class WeatherWidget extends ConsumerWidget {
  /// When [slim] is true, renders only "⛅ 21°C" — no card, no Lottie, no extras.
  final bool slim;
  const WeatherWidget({super.key, this.slim = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weatherAsync = ref.watch(weatherProvider);

    if (slim) {
      return weatherAsync.when(
        loading: () => const SizedBox.shrink(),
        error: (err, st) => const SizedBox.shrink(),
        data: (w) => Text(
          '${w.emoji}  ${w.tempC}°C',
          style: const TextStyle(
            color: AppColors.durTextPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.durSurface.withAlpha(180),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.durBorder),
      ),
      child: weatherAsync.when(
        loading: () => const _WeatherLoading(),
        error: (e, _) => const _WeatherError(),
        data: (w) => _WeatherBody(weather: w),
      ),
    );
  }
}

class _WeatherBody extends StatelessWidget {
  final _WeatherData weather;
  const _WeatherBody({required this.weather});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Animated Lottie icon — emoji shown while loading and on error.
        // ClipRect stops overshooting phone_portrait animation elements
        // from bleeding outside the 48×48 box.
        // phone_portrait Lotties have a tall viewport (≈360×800).
        // fitWidth scales to fill 48px wide; ClipRect crops the extra height.
        // Alignment.center shows the middle of the composition where the
        // main graphic sits.
        SizedBox(
          width: 48,
          height: 48,
          child: ClipRect(
            child: Align(
              alignment: Alignment.center,
              child: Lottie.network(
                weather.lottieUrl,
                width: 48,
                fit: BoxFit.fitWidth,
                repeat: true,
                frameBuilder: (ctx, child, composition) {
                  if (composition == null) {
                    return Center(
                      child: Text(
                        weather.emoji,
                        style: const TextStyle(fontSize: 28),
                      ),
                    );
                  }
                  return child;
                },
                errorBuilder: (ctx, e, st) => Center(
                  child: Text(
                    weather.emoji,
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${weather.tempC}°C  ${weather.description}',
                style: const TextStyle(
                  color: AppColors.durTextPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                'Feels ${weather.feelsLikeC}°C · ${weather.humidity}% humidity',
                style: const TextStyle(
                  color: AppColors.durTextSecondary,
                  fontSize: 10.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WeatherLoading extends StatelessWidget {
  const _WeatherLoading();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: AppColors.durGold,
          ),
        ),
        SizedBox(width: 8),
        Text(
          'Fetching weather…',
          style: TextStyle(color: AppColors.durTextMuted, fontSize: 11),
        ),
      ],
    );
  }
}

class _WeatherError extends StatelessWidget {
  const _WeatherError();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Icon(Icons.cloud_off_outlined, color: AppColors.durTextMuted, size: 16),
        SizedBox(width: 6),
        Text(
          'Weather unavailable',
          style: TextStyle(color: AppColors.durTextMuted, fontSize: 11),
        ),
      ],
    );
  }
}
