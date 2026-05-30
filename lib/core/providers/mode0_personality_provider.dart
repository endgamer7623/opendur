import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:opendur/core/services/mode0_personality_service.dart';

/// Exposes the personality engine's live mood ValueNotifier for widgets.
///
/// Consume with:
/// ```dart
/// final moodNotifier = ref.watch(mode0MoodProvider);
/// ValueListenableBuilder<double>(
///   valueListenable: moodNotifier,
///   builder: (context, moodValue, _) {
///     // moodValue is in [-100, 100]
///     // Map to AppColors.negative → AppColors.durGold → AppColors.positive
///     return _MoodBar(value: moodValue);
///   },
/// )
/// ```
final mode0MoodProvider = Provider<ValueNotifier<double>>(
  (_) => Mode0PersonalityService.instance.mood,
);
