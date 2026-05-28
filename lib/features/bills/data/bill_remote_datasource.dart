import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/features/bills/domain/bill_model.dart';

/// Remote data source — calls the FastAPI backend for bill operations.
/// Used by BillRepository when the backend is preferred over direct Firestore.
class BillRemoteDataSource {
  final ApiService _api;
  BillRemoteDataSource({ApiService? api}) : _api = api ?? ApiService.instance;

  Future<List<BillModel>> fetchAll() async {
    final res = await _api.get<List>('/bills');
    return (res.data as List)
        .map((j) => BillModel.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  Future<List<BillModel>> fetchUpcoming({int days = 30}) async {
    final res =
        await _api.get<List>('/bills/upcoming', queryParameters: {'days': days});
    return (res.data as List)
        .map((j) => BillModel.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  Future<BillModel> create(BillModel bill) async {
    final res = await _api.post<Map<String, dynamic>>('/bills', data: bill.toJson());
    return BillModel.fromJson(res.data!);
  }

  Future<BillModel> update(BillModel bill) async {
    final res = await _api.patch<Map<String, dynamic>>(
        '/bills/${bill.id}', data: bill.toJson());
    return BillModel.fromJson(res.data!);
  }

  Future<void> delete(String billId) => _api.delete('/bills/$billId');
}
