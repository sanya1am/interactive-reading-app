import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/di/injection.dart';
import 'firebase_options.dart';

const _androidAppCheckDebugToken = String.fromEnvironment('APP_CHECK_DEBUG_TOKEN');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options:
    DefaultFirebaseOptions.currentPlatform,
  );

  if (kDebugMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    debugPrint(_androidAppCheckDebugToken.trim().isEmpty
        ? 'App Check: using the device debug token (APP_CHECK_DEBUG_TOKEN is missing)'
        : 'App Check: using the configured Android debug token');
  }

  await FirebaseAppCheck.instance.activate(
    providerAndroid: kDebugMode
        ? const AndroidDebugProvider(
            debugToken: _androidAppCheckDebugToken == ''
                ? null
                : _androidAppCheckDebugToken,
          )
        : const AndroidPlayIntegrityProvider(),

    providerApple: kDebugMode
        ? const AppleDebugProvider()
        : const AppleAppAttestProvider(),
  );

  await sl.init();

  runApp(
    const InteractiveReadingApp(),
  );
}