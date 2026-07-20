import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:opendur/features/auth/domain/user_model.dart';
import 'package:flutter/material.dart';

class AuthRepository {
  final FirebaseService _firebase;
  AuthRepository({FirebaseService? firebase})
    : _firebase = firebase ?? FirebaseService.instance;

  // ── Google Sign-In ────────────────────────────────────────────────────────
  Future<UserCredential> signInWithGoogle() async {
    debugPrint('=== [AuthRepository] GOOGLE SIGN-IN START ===');
    try {
      debugPrint(
        '🔑 [AuthRepository] signInWithGoogle: Triggering GoogleSignIn().signIn()',
      );
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        debugPrint(
          '🔑 [AuthRepository] signInWithGoogle: Google sign-in cancelled',
        );
        throw Exception('Google sign-in cancelled');
      }
      debugPrint(
        '🔑 [AuthRepository] signInWithGoogle: Google user - email=${googleUser.email}, displayName=${googleUser.displayName}',
      );

      final googleAuth = await googleUser.authentication;
      debugPrint(
        '🔑 [AuthRepository] signInWithGoogle: Google auth obtained, creating credential',
      );
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      debugPrint(
        '🔑 [AuthRepository] signInWithGoogle: Signing into Firebase with credential...',
      );
      final userCredential = await _firebase.auth.signInWithCredential(
        credential,
      );
      debugPrint(
        '🔑 [AuthRepository] signInWithGoogle: Firebase sign-in success, uid=${userCredential.user?.uid}',
      );

      await _createUserDocIfNeeded(userCredential.user!);
      debugPrint(
        '🔑 [AuthRepository] signInWithGoogle: User doc ensured, returning credential',
      );
      return userCredential;
    } catch (e, stack) {
      debugPrint('❌ [AuthRepository] signInWithGoogle ERROR: $e');
      debugPrint('🔑 [AuthRepository] Stack trace: $stack');
      rethrow;
    }
  }

  // ── Email/Password Sign-In ────────────────────────────────────────────────
  Future<UserCredential> signInWithEmail(String email, String password) async {
    debugPrint('=== [AuthRepository] EMAIL SIGN-IN START ===');
    debugPrint('🔑 [AuthRepository] signInWithEmail: Email=$email');
    try {
      final cred = await _firebase.auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      debugPrint(
        '🔑 [AuthRepository] signInWithEmail: Success, uid=${cred.user?.uid}',
      );
      await _createUserDocIfNeeded(cred.user!);
      debugPrint(
        '🔑 [AuthRepository] signInWithEmail: User doc ensured, returning credential',
      );
      return cred;
    } catch (e, stack) {
      debugPrint('❌ [AuthRepository] signInWithEmail ERROR: $e');
      debugPrint('🔑 [AuthRepository] Stack trace: $stack');
      rethrow;
    }
  }

  Future<UserCredential> createAccountWithEmail(
    String email,
    String password,
    String displayName,
  ) async {
    debugPrint('=== [AuthRepository] CREATE ACCOUNT START ===');
    debugPrint(
      '🔑 [AuthRepository] createAccountWithEmail: Email=$email, Name=$displayName',
    );
    try {
      final cred = await _firebase.auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      debugPrint(
        '🔑 [AuthRepository] createAccountWithEmail: Firebase user created, uid=${cred.user?.uid}',
      );

      await cred.user!.updateDisplayName(displayName);
      debugPrint(
        '🔑 [AuthRepository] createAccountWithEmail: Display name updated',
      );

      await _createUserDocIfNeeded(cred.user!);
      debugPrint(
        '🔑 [AuthRepository] createAccountWithEmail: User doc ensured, returning credential',
      );
      return cred;
    } catch (e, stack) {
      debugPrint('❌ [AuthRepository] createAccountWithEmail ERROR: $e');
      debugPrint('🔑 [AuthRepository] Stack trace: $stack');
      rethrow;
    }
  }

  // ── Password reset ────────────────────────────────────────────────────────
  Future<void> sendPasswordResetEmail(String email) async {
    debugPrint('=== [AuthRepository] PASSWORD RESET START ===');
    debugPrint('🔑 [AuthRepository] sendPasswordResetEmail: Email=$email');
    try {
      await _firebase.auth.sendPasswordResetEmail(email: email);
      debugPrint('🔑 [AuthRepository] sendPasswordResetEmail: Email sent');
    } catch (e, stack) {
      debugPrint('❌ [AuthRepository] sendPasswordResetEmail ERROR: $e');
      debugPrint('🔑 [AuthRepository] Stack trace: $stack');
      rethrow;
    }
  }

  // ── Sign out ──────────────────────────────────────────────────────────────
  Future<void> signOut() async {
    debugPrint('=== [AuthRepository] SIGN OUT START ===');
    try {
      if (defaultTargetPlatform != TargetPlatform.windows) {
        await GoogleSignIn().signOut();
        debugPrint('🔑 [AuthRepository] signOut: Google sign-out done');
      }
      await _firebase.auth.signOut();
      debugPrint('🔑 [AuthRepository] signOut: Firebase sign-out done');
    } catch (e) {
      debugPrint('❌ [AuthRepository] signOut ERROR: $e');
      rethrow;
    }
  }

  // ── Firestore user doc ────────────────────────────────────────────────────
  Future<void> _createUserDocIfNeeded(User user) async {
    debugPrint(
      '🔑 [AuthRepository] _createUserDocIfNeeded: Checking doc for uid=${user.uid}',
    );
    final doc = _firebase.userDoc(user.uid);
    try {
      final snap = await doc.get();
      if (!snap.exists) {
        debugPrint(
          '🔑 [AuthRepository] _createUserDocIfNeeded: Doc does not exist. Creating...',
        );
        final newUser = UserModel(
          uid: user.uid,
          displayName: user.displayName ?? 'OpenDur User',
          email: user.email ?? '',
          photoUrl: user.photoURL,
          createdAt: DateTime.now(),
        );
        await doc.set({
          ...newUser.toJson(),
          'createdAt': FieldValue.serverTimestamp(),
        });
        debugPrint(
          '🔑 [AuthRepository] _createUserDocIfNeeded: User doc created successfully',
        );
      } else {
        debugPrint(
          '🔑 [AuthRepository] _createUserDocIfNeeded: Doc already exists, no action',
        );
      }
    } catch (e, stack) {
      debugPrint('❌ [AuthRepository] _createUserDocIfNeeded ERROR: $e');
      debugPrint('🔑 [AuthRepository] Stack trace: $stack');
      rethrow;
    }
  }
}
