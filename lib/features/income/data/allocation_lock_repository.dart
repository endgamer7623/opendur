import 'package:opendur/core/services/api_service.dart';

class AllocationLockRepository {
  final ApiService _api;
  AllocationLockRepository({ApiService? api}) : _api = api ?? ApiService.instance;

  Future<Map<String, dynamic>> lockAllocation(String allocId, int days) async {
    final response = await _api.post(
      '/allocation/$allocId/lock',
      data: {'days': days},
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> requestUnlock(String allocId) async {
    final response = await _api.post('/allocation/$allocId/unlock-request', data: {});
    return response.data as Map<String, dynamic>;
  }
}
