// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'trade_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_$TradeModelImpl _$$TradeModelImplFromJson(
  Map<String, dynamic> json,
) => _$TradeModelImpl(
  id: json['id'] as String,
  symbol: json['symbol'] as String,
  type: $enumDecodeNullable(_$TradeTypeEnumMap, json['type']) ?? TradeType.long,
  entryDate: const TimestampConverter().fromJson(json['entryDate']),
  entryPrice: (json['entryPrice'] as num).toDouble(),
  exitDate: const NullableTimestampConverter().fromJson(json['exitDate']),
  exitPrice: (json['exitPrice'] as num?)?.toDouble(),
  profitLoss: (json['profitLoss'] as num?)?.toDouble(),
  reasoning: json['reasoning'] as String? ?? '',
  outcome:
      $enumDecodeNullable(_$TradeOutcomeEnumMap, json['outcome']) ??
      TradeOutcome.open,
  createdAt: const TimestampConverter().fromJson(json['createdAt']),
);

Map<String, dynamic> _$$TradeModelImplToJson(_$TradeModelImpl instance) =>
    <String, dynamic>{
      'id': instance.id,
      'symbol': instance.symbol,
      'type': _$TradeTypeEnumMap[instance.type]!,
      'entryDate': const TimestampConverter().toJson(instance.entryDate),
      'entryPrice': instance.entryPrice,
      'exitDate': const NullableTimestampConverter().toJson(instance.exitDate),
      'exitPrice': instance.exitPrice,
      'profitLoss': instance.profitLoss,
      'reasoning': instance.reasoning,
      'outcome': _$TradeOutcomeEnumMap[instance.outcome]!,
      'createdAt': const TimestampConverter().toJson(instance.createdAt),
    };

const _$TradeTypeEnumMap = {TradeType.long: 'long', TradeType.short: 'short'};

const _$TradeOutcomeEnumMap = {
  TradeOutcome.win: 'win',
  TradeOutcome.loss: 'loss',
  TradeOutcome.open: 'open',
};
