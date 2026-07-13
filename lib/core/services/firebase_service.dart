import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Thin wrapper around Firebase services.
/// Provides typed Firestore collection references for all data models.
class FirebaseService {
  FirebaseService._();
  static final FirebaseService instance = FirebaseService._();

  final FirebaseAuth auth = FirebaseAuth.instance;
  final FirebaseFirestore firestore = FirebaseFirestore.instance;

  // ── Auth helpers ─────────────────────────────────────────────────────────
  User? get currentUser {
    debugPrint(
      '🔥 [firebase_service] currentUser called, uid=${auth.currentUser?.uid}',
    );
    return auth.currentUser;
  }

  String? get uid {
    debugPrint('🔥 [firebase_service] uid called, uid=${currentUser?.uid}');
    return currentUser?.uid;
  }

  Stream<User?> get authStateChanges {
    debugPrint('🔥 [firebase_service] authStateChanges stream requested');
    return auth.authStateChanges().map((user) {
      debugPrint(
        '🔥 [firebase_service] authStateChanges event: user=${user?.uid}',
      );
      return user;
    });
  }

  // ── Firestore collection refs ─────────────────────────────────────────────
  CollectionReference<Map<String, dynamic>> get users {
    debugPrint('🔥 [firebase_service] users collection ref requested');
    return firestore.collection('users');
  }

  DocumentReference<Map<String, dynamic>> userDoc(String uid) {
    debugPrint('🔥 [firebase_service] userDoc requested for uid=$uid');
    return users.doc(uid);
  }

  CollectionReference<Map<String, dynamic>> bills(String uid) {
    debugPrint('🔥 [firebase_service] bills collection requested for uid=$uid');
    return users.doc(uid).collection('bills');
  }

  CollectionReference<Map<String, dynamic>> income(String uid) {
    debugPrint('🔥 [firebase_service] income collection requested for uid=$uid');
    return users.doc(uid).collection('income');
  }

  CollectionReference<Map<String, dynamic>> allocations(String uid) {
    debugPrint(
      '🔥 [firebase_service] allocations collection requested for uid=$uid',
    );
    return users.doc(uid).collection('allocations');
  }

  CollectionReference<Map<String, dynamic>> savingsGoals(String uid) {
    debugPrint(
      '🔥 [firebase_service] savingsGoals collection requested for uid=$uid',
    );
    return users.doc(uid).collection('savings_goals');
  }

  CollectionReference<Map<String, dynamic>> investments(String uid) {
    debugPrint(
      '🔥 [firebase_service] investments collection requested for uid=$uid',
    );
    return users.doc(uid).collection('investments');
  }

  CollectionReference<Map<String, dynamic>> chatMessages(String uid) {
    debugPrint(
      '🔥 [firebase_service] chatMessages collection requested for uid=$uid',
    );
    return users.doc(uid).collection('chat_messages');
  }

  CollectionReference<Map<String, dynamic>> evidence(String uid) {
    return users.doc(uid).collection('evidence');
  }
}
