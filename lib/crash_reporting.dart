import 'dart:async' show unawaited;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

bool _enabled = false;

/// Sends crashes to Firebase Crashlytics in release builds of a real project.
/// Debug runs, the local emulator demo and the web build never send reports.
Future<void> enableCrashReporting({required bool realProject}) async {
  if (kIsWeb) return;
  final crashlytics = FirebaseCrashlytics.instance;
  _enabled = realProject && !kDebugMode;
  try {
    await crashlytics.setCrashlyticsCollectionEnabled(_enabled);
  } catch (_) {
    _enabled = false;
    return;
  }
  if (!_enabled) return;
  FlutterError.onError = crashlytics.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    crashlytics.recordError(error, stack, fatal: true);
    return true;
  };
}

/// Records an error the app handled, such as a rule denial, without personal
/// data: only the error type, its code and the stack.
void reportHandledError(Object error, [StackTrace? stack]) {
  if (!_enabled) return;
  unawaited(
    FirebaseCrashlytics.instance.recordError(
      error,
      stack ?? StackTrace.current,
      reason: 'handled',
      printDetails: false,
    ),
  );
}
