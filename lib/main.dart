import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:opendur/app.dart';
import 'package:opendur/core/services/hive_service.dart';
import 'package:opendur/core/services/notification_service.dart';
import 'package:opendur/firebase_options.dart';
import 'package:window_manager/window_manager.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to portrait orientation on mobile only
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }

  // Set system overlay style for dark theme
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // Firebase init
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Hive (offline cache + command history) init
  await HiveService.instance.init();

  // FCM / local notifications
  await NotificationService.instance.init();

  // Windows: initialise as unified sidebar (280×520, always-on-top, frameless)
  // at the left edge of the screen.
  if (defaultTargetPlatform == TargetPlatform.windows) {
    await windowManager.ensureInitialized();
    const opts = WindowOptions(
      size: Size(280, 520),
      title: 'DUR',
      titleBarStyle: TitleBarStyle.hidden,
      alwaysOnTop: true,
      skipTaskbar: false,
      backgroundColor: Colors.transparent,
    );
    await windowManager.waitUntilReadyToShow(opts, () async {
      // setAsFrameless() removes WS_THICKFRAME and calls
      // DwmExtendFrameIntoClientArea(-1,-1,-1,-1), enabling per-pixel alpha
      // compositing through DWM. Without this, areas outside the Flutter
      // ClipRRect show the Win32 window's default white background instead
      // of being transparent.
      await windowManager.setAsFrameless();
      await windowManager.show();
      await windowManager.setPosition(const Offset(0, 180));
      debugPrint('🔄 [Window] Ready: unified sidebar 280×520 at (0,180)');
    });
  }

  runApp(const ProviderScope(child: OpenDurApp()));
}
