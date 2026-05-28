import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/services/api_service.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:opendur/features/income/domain/allocation_result_model.dart';
import 'package:opendur/features/income/domain/income_entry_model.dart';

class IncomeRepository {
  final FirebaseService _firebase;
  final ApiService _api;
  final _uuid = const Uuid();

  IncomeRepository({FirebaseService? firebase, ApiService? api})
      : _firebase = firebase ?? FirebaseService.instance,
        _api = api ?? ApiService.instance;

  String get _uid => _firebase.uid ?? '';

  Stream<List<IncomeEntryModel>> watchAll() {
    return _firebase
        .income(_uid)
        .orderBy('date', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) =>
                IncomeEntryModel.fromJson({...d.data(), 'id': d.id}))
            .toList());
  }

  Future<String> recordIncome(IncomeEntryModel entry) async {
    final id = _uuid.v4();
    await _firebase.income(_uid).doc(id).set({
      ...entry.copyWith(id: id).toJson(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    return id;
  }

  /// Calls the Python allocation engine and returns the result.
  Future<AllocationResultModel> runAllocation(
      String incomeId, double incomeAmount) async {
    final response = await _api.post('/allocation/run', data: {
      'income_id': incomeId,
      'income_amount': incomeAmount,
      'currency': 'UGX',
    });
    return AllocationResultModel.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> delete(String incomeId) async {
    await _firebase.income(_uid).doc(incomeId).delete();
  }
}
