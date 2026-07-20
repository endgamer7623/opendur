import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:opendur/core/services/bill_reset_service.dart';
import 'package:opendur/core/theme/app_theme.dart';
import 'package:opendur/core/utils/window_manager_helper.dart';
import 'package:opendur/features/auth/presentation/login_screen.dart';
import 'package:opendur/features/bills/data/bill_repository.dart';
import 'package:opendur/features/unified/unified_screen.dart';
import 'package:opendur/shared/providers/user_provider.dart';

/// Root widget — single unified mode.
/// No outer ScreenUtilInit: the finance panel overlay has its own
/// ScreenUtilInit(360, 800) with a MediaQuery override, matching the
/// wallpaper-mode pattern that prevents the ScreenUtil singleton from
/// computing a wrong scale factor for the sidebar.
class OpenDurApp extends ConsumerStatefulWidget {
  const OpenDurApp({super.key});

  @override
  ConsumerState<OpenDurApp> createState() => _OpenDurAppState();
}

class _OpenDurAppState extends ConsumerState<OpenDurApp>
    with WidgetsBindingObserver {
  ProviderSubscription<AsyncValue<dynamic>>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _setupResetService();
      // Set the window to unified sidebar size on startup.
      if (defaultTargetPlatform == TargetPlatform.windows) {
        WindowManagerHelper.setUnifiedMode();
      }
    });
  }

  void _setupResetService() {
    _authSub = ref.listenManual(authStateProvider, (_, next) {
      final uid = next.valueOrNull?.uid;
      if (uid != null) {
        BillResetService.instance.start(BillRepository());
      } else {
        BillResetService.instance.stop();
      }
    }, fireImmediately: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      debugPrint('🔔 [BillReset] App resumed — running reset check');
      BillResetService.instance.checkAndReset(BillRepository());
    }
  }

  @override
  void dispose() {
    _authSub?.close();
    BillResetService.instance.stop();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ScreenUtilInit with the sidebar design size (280×520) so that
    // AppTheme / AppTextStyles can call .sp without LateInitializationError.
    // Scale = 1.0 at sidebar size. The finance panel overlay has its own
    // inner ScreenUtilInit(360,800) + MediaQuery override that re-initialises
    // the singleton correctly — identical to the wallpaper _Mode1Panel pattern.
    return ScreenUtilInit(
      designSize: const Size(280, 520),
      minTextAdapt: true,
      builder: (_, child) => MaterialApp(
        title: 'DUR',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: child,
      ),
      child: const _AuthGate(),
    );
  }
}

/// Shows the login screen when signed out, the unified sidebar once
/// Firebase Auth confirms a user — reactive, no manual navigation needed
/// (there is no GoRouter above this in the widget tree).
class _AuthGate extends ConsumerWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    return authState.when(
      data: (user) => user == null ? const LoginScreen() : const UnifiedScreen(),
      loading: () => const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => const LoginScreen(),
    );
  }
}
