import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/features/investments/domain/live_account_model.dart';

/// Read-only bridge to the backend's live broker endpoints
/// (Trading212 official API, Exness via a local MT5 terminal).
class LiveAccountsRepository {
  Future<LiveAccountsStatus> getStatus() async {
    final r = await ApiService.instance.get('/investments/live/status');
    return LiveAccountsStatus.fromJson(r.data as Map<String, dynamic>);
  }

  Future<Trading212Account> getTrading212() async {
    final r = await ApiService.instance.get('/investments/live/trading212');
    return Trading212Account.fromJson(r.data as Map<String, dynamic>);
  }

  Future<ExnessAccount> getExness() async {
    final r = await ApiService.instance.get('/investments/live/exness');
    return ExnessAccount.fromJson(r.data as Map<String, dynamic>);
  }
}
