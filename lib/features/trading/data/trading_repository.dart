import 'package:dio/dio.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/features/trading/domain/trade_model.dart';

class TradingRepository {
  final ApiService _api;
  TradingRepository({ApiService? api}) : _api = api ?? ApiService.instance;

  Future<List<TradeModel>> listTrades({int limit = 30}) async {
    final response = await _api.get('/trades', queryParameters: {'limit': limit});
    final data = response.data as List<dynamic>;
    return data
        .map((e) => TradeModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> createTrade({
    required String symbol,
    required TradeType type,
    required DateTime entryDate,
    required double entryPrice,
    required String reasoning,
  }) async {
    await _api.post('/trades', data: {
      'symbol': symbol,
      'type': type.name,
      'entryDate': entryDate.toIso8601String(),
      'entryPrice': entryPrice,
      'reasoning': reasoning,
    });
  }

  Future<void> closeTrade(
    String tradeId, {
    required double exitPrice,
    required DateTime exitDate,
  }) async {
    await _api.patch('/trades/$tradeId', data: {
      'exitPrice': exitPrice,
      'exitDate': exitDate.toIso8601String(),
    });
  }

  Future<void> deleteTrade(String tradeId) async {
    await _api.delete('/trades/$tradeId');
  }

  Future<Map<String, dynamic>> getStats() async {
    final response = await _api.get('/trades/stats');
    return response.data as Map<String, dynamic>;
  }

  Future<String> getAnalysis({String message = '', bool isProactive = false}) async {
    final response = await _api.post('/trades/intel', data: {
      'message': message,
      'is_proactive': isProactive,
    });
    return (response.data as Map<String, dynamic>)['reply'] as String? ?? '';
  }

  Future<CsvAnalysisResult> analyzeCSV(String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: filePath.split(RegExp(r'[/\\]')).last,
      ),
    });
    final response = await _api.post<Map<String, dynamic>>(
      '/trades/analyze-csv',
      data: formData,
    );
    final data = response.data ?? {};
    return CsvAnalysisResult(
      reply: (data['reply'] as String?) ?? '',
      rowCount: (data['row_count'] as int?) ?? 0,
      netPnl: (data['net_pnl'] as num?)?.toDouble() ?? 0.0,
      investmentAction: (data['investment_action'] as String?) ?? 'none',
      investmentId: data['investment_id'] as String?,
    );
  }
}

class CsvAnalysisResult {
  final String reply;
  final int rowCount;
  final double netPnl;
  final String investmentAction; // "created" | "updated" | "none"
  final String? investmentId;

  const CsvAnalysisResult({
    required this.reply,
    required this.rowCount,
    required this.netPnl,
    required this.investmentAction,
    this.investmentId,
  });
}
