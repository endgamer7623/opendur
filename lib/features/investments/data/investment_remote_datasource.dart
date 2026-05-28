import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/features/investments/domain/investment_model.dart';

/// Remote data source — calls the FastAPI backend for investment operations.
class InvestmentRemoteDataSource {
  final ApiService _api;
  InvestmentRemoteDataSource({ApiService? api})
      : _api = api ?? ApiService.instance;

  Future<List<InvestmentModel>> fetchAll() async {
    final res = await _api.get<List>('/investments');
    return (res.data as List)
        .map((j) => InvestmentModel.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> fetchSummary() async {
    final res =
        await _api.get<Map<String, dynamic>>('/investments/summary');
    return res.data!;
  }

  Future<InvestmentModel> create(InvestmentModel inv) async {
    final res = await _api
        .post<Map<String, dynamic>>('/investments', data: inv.toJson());
    return InvestmentModel.fromJson(res.data!);
  }

  Future<InvestmentModel> update(InvestmentModel inv) async {
    final res = await _api.patch<Map<String, dynamic>>(
        '/investments/${inv.id}', data: inv.toJson());
    return InvestmentModel.fromJson(res.data!);
  }

  Future<void> delete(String invId) => _api.delete('/investments/$invId');
}
