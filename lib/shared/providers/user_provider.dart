import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:opendur/features/auth/domain/user_model.dart';
import 'package:opendur/core/services/firebase_service.dart';
import 'package:flutter/material.dart';

/// Streams the current Firebase auth user.
final authStateProvider = StreamProvider<User?>((ref) {
  debugPrint('👤 [user_provider] authStateProvider: Creating stream...');
  final stream = FirebaseService.instance.authStateChanges;
  stream.listen(
    (user) => debugPrint(
      '👤 [user_provider] authStateStream: user=${user?.uid}, email=${user?.email}',
    ),
    onError: (error) =>
        debugPrint('👤 [user_provider] authStateStream ERROR: $error'),
    onDone: () => debugPrint('👤 [user_provider] authStateStream: done'),
  );
  return stream;
});

/// Streams the current user's Firestore profile document.
final userProfileProvider = StreamProvider<UserModel?>((ref) {
  final authState = ref.watch(authStateProvider);
  debugPrint(
    '👤 [user_provider] userProfileProvider: Rebuilding, authState=$authState',
  );
  return authState.when(
    data: (user) {
      if (user == null) {
        debugPrint(
          '👤 [user_provider] userProfileProvider: No user, returning empty stream.',
        );
        return const Stream.empty();
      }
      debugPrint(
        '👤 [user_provider] userProfileProvider: User found, listening to profile doc for uid=${user.uid}',
      );
      return FirebaseService.instance.userDoc(user.uid).snapshots().map((snap) {
        if (!snap.exists || snap.data() == null) {
          debugPrint(
            '👤 [user_provider] userProfileProvider: Profile doc does not exist or is null for uid=${user.uid}',
          );
          return null;
        }
        debugPrint(
          '👤 [user_provider] userProfileProvider: Profile doc data: ${snap.data()}',
        );
        return UserModel.fromJson(snap.data()!);
      });
    },
    loading: () {
      debugPrint(
        '👤 [user_provider] userProfileProvider: Auth state loading, returning empty stream.',
      );
      return const Stream.empty();
    },
    error: (err, stack) {
      debugPrint('👤 [user_provider] userProfileProvider: Auth state error: $err');
      debugPrint('👤 [user_provider] Stack: $stack');
      return const Stream.empty();
    },
  );
});

/// Selected currency code (from user profile, default UGX).
final currencyProvider = Provider<String>((ref) {
  final profile = ref.watch(userProfileProvider);
  final currency = profile.maybeWhen(
    data: (user) => user?.currency ?? 'UGX',
    orElse: () => 'UGX',
  );
  debugPrint('👤 [user_provider] currencyProvider: currency=$currency');
  return currency;
});

/// Net worth from user profile doc (updated by allocation engine).
final netWorthProvider = Provider<double>((ref) {
  final profile = ref.watch(userProfileProvider);
  final netWorth = profile.maybeWhen(
    data: (user) => user?.totalNetWorth ?? 0.0,
    orElse: () => 0.0,
  );
  debugPrint('👤 [user_provider] netWorthProvider: netWorth=$netWorth');
  return netWorth;
});
