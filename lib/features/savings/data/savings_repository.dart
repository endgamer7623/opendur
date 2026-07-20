import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:opendur/features/savings/domain/savings_goal_model.dart';

class SavingsRepository {
  final FirebaseService _firebase;
  final _uuid = const Uuid();

  SavingsRepository({FirebaseService? firebase})
      : _firebase = firebase ?? FirebaseService.instance;

  String get _uid => _firebase.uid ?? '';

  Stream<List<SavingsGoalModel>> watchAll() {
    // No orderBy — compound queries trigger a Firestore Windows threading bug
    // where the C++ SDK delivers callbacks on a non-platform thread, crashing
    // the app. Sort in Dart instead.
    return _firebase.savingsGoals(_uid).snapshots().map((snap) {
      final items = snap.docs
          .map((d) => SavingsGoalModel.fromJson({...d.data(), 'id': d.id}))
          .toList();
      items.sort((a, b) => a.priority.compareTo(b.priority));
      return items;
    });
  }

  Future<void> add(SavingsGoalModel goal) async {
    final id = _uuid.v4();
    await _firebase.savingsGoals(_uid).doc(id).set({
      ...goal.copyWith(id: id).toJson(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> update(SavingsGoalModel goal) async {
    await _firebase.savingsGoals(_uid).doc(goal.id).update(goal.toJson());
  }

  Future<void> deposit(String goalId, double amount) async {
    final doc = await _firebase.savingsGoals(_uid).doc(goalId).get();
    if (!doc.exists) return;
    final goal = SavingsGoalModel.fromJson({...doc.data()!, 'id': doc.id});
    final newAmount = goal.currentAmount + amount;
    await _firebase.savingsGoals(_uid).doc(goalId).update({
      'currentAmount': newAmount,
      'isCompleted': newAmount >= goal.targetAmount,
    });
  }

  Future<void> delete(String goalId) async {
    await _firebase.savingsGoals(_uid).doc(goalId).delete();
  }
}
