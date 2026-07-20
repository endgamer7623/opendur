import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:opendur/core/constants/app_colors.dart';
import 'package:opendur/core/constants/app_strings.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/router/app_router.dart';
import 'package:opendur/features/auth/data/auth_repository.dart';

final _authRepoProvider = Provider((_) {
  debugPrint('🔑 [login_screen] _authRepoProvider: Creating AuthRepository');
  return AuthRepository();
});
final _loginLoadingProvider = StateProvider((_) {
  debugPrint('🔑 [login_screen] _loginLoadingProvider: Initial state false');
  return false;
});

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() {
    debugPrint('🔑 [login_screen] LoginScreen createState called');
    return _LoginScreenState();
  }
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _showEmailForm = false;
  bool _obscurePassword = true;
  bool _isSignUp = false;

  @override
  void initState() {
    super.initState();
    debugPrint('🔑 === [login_screen] LOGIN SCREEN INITIALIZED ===');
  }

  @override
  void dispose() {
    debugPrint('🔑 === [login_screen] LOGIN SCREEN DISPOSED ===');
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _googleSignIn() async {
    debugPrint('🔑 === [login_screen] GOOGLE SIGN-IN BUTTON PRESSED ===');
    ref.read(_loginLoadingProvider.notifier).state = true;
    try {
      await ref.read(_authRepoProvider).signInWithGoogle();
      debugPrint(
        '🔑 [login_screen] Google sign-in success, navigating to dashboard',
      );
      // No GoRouter above this screen in the unified sidebar app — the auth
      // gate in app.dart reacts to authStateProvider and swaps screens on
      // its own. Only navigate if a GoRouter ancestor actually exists
      // (e.g. the legacy app_router.dart flow).
      if (mounted && GoRouter.maybeOf(context) != null) {
        context.go(AppRoutes.dashboard);
      }
    } catch (e, stack) {
      debugPrint('❌ [login_screen] Google sign-in error: $e');
      debugPrint('🔑 [login_screen] Stack: $stack');
      _showError(e.toString());
    } finally {
      ref.read(_loginLoadingProvider.notifier).state = false;
    }
  }

  Future<void> _emailSignIn() async {
    if (!_formKey.currentState!.validate()) {
      debugPrint('🔑 [login_screen] Email sign-in: form validation failed');
      return;
    }
    final email = _emailCtrl.text.trim();
    debugPrint('🔑 === [login_screen] EMAIL SIGN-IN ATTEMPT ===');
    debugPrint('🔑 [login_screen] Email: $email');
    ref.read(_loginLoadingProvider.notifier).state = true;
    try {
      await ref.read(_authRepoProvider).signInWithEmail(email, _passCtrl.text);
      debugPrint(
        '🔑 [login_screen] Email sign-in success, navigating to dashboard',
      );
      // No GoRouter above this screen in the unified sidebar app — the auth
      // gate in app.dart reacts to authStateProvider and swaps screens on
      // its own. Only navigate if a GoRouter ancestor actually exists
      // (e.g. the legacy app_router.dart flow).
      if (mounted && GoRouter.maybeOf(context) != null) {
        context.go(AppRoutes.dashboard);
      }
    } on FirebaseAuthException catch (e) {
      debugPrint(
        '❌ [login_screen] Email sign-in FirebaseAuthException: code=${e.code}, message=${e.message}',
      );
      _showError(_friendlyAuthError(e.code));
    } catch (e, stack) {
      debugPrint('❌ [login_screen] Email sign-in error: $e');
      debugPrint('🔑 [login_screen] Stack: $stack');
      _showError(e.toString());
    } finally {
      ref.read(_loginLoadingProvider.notifier).state = false;
    }
  }

  Future<void> _emailCreateAccount() async {
    if (!_formKey.currentState!.validate()) {
      debugPrint('🔑 [login_screen] Create account: form validation failed');
      return;
    }
    final email = _emailCtrl.text.trim();
    final name = _nameCtrl.text.trim();
    debugPrint('🔑 === [login_screen] CREATE ACCOUNT ATTEMPT ===');
    debugPrint('🔑 [login_screen] Email: $email, Name: $name');
    ref.read(_loginLoadingProvider.notifier).state = true;
    try {
      await ref
          .read(_authRepoProvider)
          .createAccountWithEmail(email, _passCtrl.text, name);
      debugPrint(
        '🔑 [login_screen] Account created successfully, navigating to dashboard',
      );
      // No GoRouter above this screen in the unified sidebar app — the auth
      // gate in app.dart reacts to authStateProvider and swaps screens on
      // its own. Only navigate if a GoRouter ancestor actually exists
      // (e.g. the legacy app_router.dart flow).
      if (mounted && GoRouter.maybeOf(context) != null) {
        context.go(AppRoutes.dashboard);
      }
    } on FirebaseAuthException catch (e) {
      debugPrint(
        '❌ [login_screen] Create account FirebaseAuthException: code=${e.code}, message=${e.message}',
      );
      _showError(_friendlyAuthError(e.code));
    } catch (e, stack) {
      debugPrint('❌ [login_screen] Create account error: $e');
      debugPrint('🔑 [login_screen] Stack: $stack');
      _showError(e.toString());
    } finally {
      ref.read(_loginLoadingProvider.notifier).state = false;
    }
  }

  Future<void> _forgotPassword() async {
    debugPrint('🔑 === [login_screen] FORGOT PASSWORD PRESSED ===');
    final emailCtrl = TextEditingController(text: _emailCtrl.text.trim());
    final formKey = GlobalKey<FormState>();
    var isLoading = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (_, setDialogState) {
            Future<void> submit() async {
              if (!formKey.currentState!.validate()) return;
              final email = emailCtrl.text.trim();
              setDialogState(() {
                isLoading = true;
                errorText = null;
              });
              try {
                await ref.read(_authRepoProvider).sendPasswordResetEmail(email);
                debugPrint('🔑 [login_screen] Password reset email sent to $email');
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Password reset email sent to $email'),
                      backgroundColor: AppColors.positive,
                    ),
                  );
                }
              } on FirebaseAuthException catch (e) {
                debugPrint(
                  '❌ [login_screen] Password reset FirebaseAuthException: code=${e.code}',
                );
                setDialogState(() {
                  isLoading = false;
                  errorText = _friendlyAuthError(e.code);
                });
              } catch (e) {
                debugPrint('❌ [login_screen] Password reset error: $e');
                setDialogState(() {
                  isLoading = false;
                  errorText = 'Something went wrong. Please try again.';
                });
              }
            }

            return AlertDialog(
              title: const Text('Reset password'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Enter your account email and we'll send you a link to reset your password.",
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      autofocus: true,
                      enabled: !isLoading,
                      onFieldSubmitted: (_) => submit(),
                      decoration: const InputDecoration(
                        labelText: AppStrings.email,
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (v) => v == null || !v.contains('@')
                          ? 'Enter a valid email'
                          : null,
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: const TextStyle(color: AppColors.negative),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isLoading
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: isLoading ? null : submit,
                  child: isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.lightBg,
                          ),
                        )
                      : const Text('Send reset link'),
                ),
              ],
            );
          },
        );
      },
    );
    emailCtrl.dispose();
  }

  String _friendlyAuthError(String code) {
    switch (code) {
      case 'user-not-found':
        return 'No account found for this email. Please sign up.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Please sign in.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      default:
        return 'Authentication failed. Please try again.';
    }
  }

  void _showError(String msg) {
    debugPrint('🔑 [login_screen] Showing error snackbar: $msg');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.negative),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = ref.watch(_loginLoadingProvider);
    debugPrint(
      '🔑 [login_screen] build: isLoading=$isLoading, _showEmailForm=$_showEmailForm, _isSignUp=$_isSignUp',
    );

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 60),

              // ── Logo & tagline ─────────────────────────────────────────
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.cardGradientStart,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.diamond_outlined,
                      color: AppColors.lightBg,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    AppStrings.appName,
                    style: AppTextStyles.displaySmall.copyWith(
                      color: AppColors.cardGradientStart,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                AppStrings.appTagline,
                style: AppTextStyles.bodyLarge.copyWith(
                  color: AppColors.lightTextSecondary,
                ),
              ),

              const SizedBox(height: 64),

              Text('Welcome back', style: AppTextStyles.displaySmall),
              const SizedBox(height: 8),
              Text(
                'Sign in to continue',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.lightTextSecondary,
                ),
              ),

              const SizedBox(height: 40),

              // ── Google sign-in (not supported on Windows desktop) ──────
              if (defaultTargetPlatform != TargetPlatform.windows) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: isLoading ? null : _googleSignIn,
                    icon: const Text('🔷', style: TextStyle(fontSize: 18)),
                    label: Text(AppStrings.signInWithGoogle),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // ── Email toggle ───────────────────────────────────────────
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () {
                    debugPrint('🔑 [login_screen] Toggle email form pressed');
                    setState(() {
                      _showEmailForm = !_showEmailForm;
                      if (!_showEmailForm) _isSignUp = false;
                    });
                  },
                  child: Text(AppStrings.signInWithEmail),
                ),
              ),

              if (_showEmailForm) ...[
                const SizedBox(height: 16),
                Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      if (_isSignUp) ...[
                        TextFormField(
                          controller: _nameCtrl,
                          keyboardType: TextInputType.name,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Full Name',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'Enter your name'
                              : null,
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: AppStrings.email,
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) => v == null || !v.contains('@')
                            ? 'Enter a valid email'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passCtrl,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: AppStrings.password,
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                        validator: (v) => v == null || v.length < 6
                            ? 'Password must be 6+ characters'
                            : null,
                      ),
                      if (!_isSignUp) ...[
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: isLoading ? null : _forgotPassword,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              'Forgot password?',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.lightTextSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: isLoading
                              ? null
                              : (_isSignUp
                                    ? _emailCreateAccount
                                    : _emailSignIn),
                          child: isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.lightBg,
                                  ),
                                )
                              : Text(_isSignUp ? 'Create Account' : 'Sign In'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () {
                          debugPrint(
                            '🔑 [login_screen] Toggle sign-in/sign-up mode',
                          );
                          setState(() {
                            _isSignUp = !_isSignUp;
                            _formKey.currentState?.reset();
                            _nameCtrl.clear();
                          });
                        },
                        child: Text(
                          _isSignUp
                              ? 'Already have an account? Sign in'
                              : "Don't have an account? Create one",
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.lightTextSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
