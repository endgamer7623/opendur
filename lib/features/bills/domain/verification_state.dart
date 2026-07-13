import 'package:json_annotation/json_annotation.dart';

@JsonEnum(valueField: 'value')
enum VerificationState {
  attested('attested'),
  evidencePending('evidence_pending'),
  verified('verified'),
  driftFlagged('drift_flagged'),
  notApplicable('not_applicable');

  const VerificationState(this.value);
  final String value;

  static VerificationState fromJson(String? raw) {
    if (raw == null) return VerificationState.attested;
    return VerificationState.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => VerificationState.attested,
    );
  }

  String toJson() => value;
}
