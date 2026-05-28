import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:opendur/core/utils/timestamp_converter.dart';

part 'trade_model.freezed.dart';
part 'trade_model.g.dart';

enum TradeType { long, short }

extension TradeTypeX on TradeType {
  String get label => this == TradeType.long ? 'Long' : 'Short';
}

enum TradeOutcome { win, loss, open }

extension TradeOutcomeX on TradeOutcome {
  String get label => const {
        TradeOutcome.win: 'Win',
        TradeOutcome.loss: 'Loss',
        TradeOutcome.open: 'Open',
      }[this]!;

  static TradeOutcome fromString(String s) => switch (s) {
        'win'  => TradeOutcome.win,
        'loss' => TradeOutcome.loss,
        _      => TradeOutcome.open,
      };
}

@freezed
class TradeModel with _$TradeModel {
  const TradeModel._();

  const factory TradeModel({
    required String id,
    required String symbol,
    @Default(TradeType.long) TradeType type,
    @TimestampConverter() required DateTime entryDate,
    required double entryPrice,
    @NullableTimestampConverter() DateTime? exitDate,
    double? exitPrice,
    double? profitLoss,
    @Default('') String reasoning,
    @Default(TradeOutcome.open) TradeOutcome outcome,
    @TimestampConverter() required DateTime createdAt,
  }) = _TradeModel;

  factory TradeModel.fromJson(Map<String, dynamic> json) =>
      _$TradeModelFromJson(json);

  bool get isOpen => outcome == TradeOutcome.open;
  double get plOrZero => profitLoss ?? 0.0;
}

List<TradeModel> get mockTrades => [];
