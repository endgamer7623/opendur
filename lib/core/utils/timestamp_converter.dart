import 'package:json_annotation/json_annotation.dart';

/// Converts Firestore Timestamps, ISO-8601 strings, or ms-since-epoch integers
/// to/from [DateTime]. Safe to use in Freezed models.
class TimestampConverter implements JsonConverter<DateTime, dynamic> {
  const TimestampConverter();

  @override
  DateTime fromJson(dynamic json) {
    if (json == null) return DateTime.now();

    // Firestore Timestamp (has .toDate())
    try {
      // ignore: avoid_dynamic_calls
      return (json as dynamic).toDate() as DateTime;
    } catch (_) {}

    if (json is String) return DateTime.parse(json);
    if (json is int) return DateTime.fromMillisecondsSinceEpoch(json);

    // Firestore map representation {_seconds: int, _nanoseconds: int}
    if (json is Map) {
      final s = json['_seconds'] ?? json['seconds'];
      if (s != null) return DateTime.fromMillisecondsSinceEpoch((s as int) * 1000);
    }

    return DateTime.now();
  }

  @override
  dynamic toJson(DateTime dt) => dt.toIso8601String();
}

/// Nullable variant of [TimestampConverter].
class NullableTimestampConverter implements JsonConverter<DateTime?, dynamic> {
  const NullableTimestampConverter();

  @override
  DateTime? fromJson(dynamic json) {
    if (json == null) return null;
    return const TimestampConverter().fromJson(json);
  }

  @override
  dynamic toJson(DateTime? dt) => dt?.toIso8601String();
}
