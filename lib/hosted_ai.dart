import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Activate attestation for this Firebase app before creating an AI client.
/// A missing web site key leaves the rest of the store available.
Future<FirebaseApp?> configureHostedAI(
  FirebaseApp app, {
  bool sideloadedAndroid = false,
}) async {
  const debugProvider =
      kDebugMode && bool.fromEnvironment('AI_APP_CHECK_DEBUG');
  const siteKey = String.fromEnvironment('AI_WEB_RECAPTCHA_SITE_KEY');
  const androidSiteKey = String.fromEnvironment(
    'AI_ANDROID_RECAPTCHA_SITE_KEY',
  );
  if (kIsWeb && !debugProvider && siteKey.isEmpty) return null;

  try {
    await FirebaseAppCheck.instanceFor(app: app).activate(
      providerAndroid: debugProvider
          ? const AndroidDebugProvider()
          : sideloadedAndroid && androidSiteKey.isNotEmpty
          ? const AndroidReCaptchaProvider(androidSiteKey)
          : const AndroidPlayIntegrityProvider(),
      providerApple: debugProvider
          ? const AppleDebugProvider()
          : const AppleDeviceCheckProvider(),
      providerWeb: !kIsWeb
          ? null
          : debugProvider
          ? WebDebugProvider()
          : ReCaptchaEnterpriseProvider(siteKey),
    );
    return app;
  } on FirebaseException {
    return null;
  }
}
