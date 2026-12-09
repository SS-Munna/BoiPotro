import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

Future<Map<String, dynamic>> callEmulator(
  String host,
  String name,
  Map<String, dynamic> data, {
  required String? token,
}) async {
  // The Android SDK waits for Play services on some local emulator images.
  // The callable protocol still verifies the Firebase Auth emulator token.
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  const deadline = Duration(seconds: 40);
  try {
    final url = Uri(
      scheme: 'http',
      host: host,
      port: 5001,
      pathSegments: ['demo-boipotro', 'us-central1', name],
    );
    final request = await client.postUrl(url);
    request.headers.contentType = ContentType.json;
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    request.write(jsonEncode({'data': data}));
    final response = await request.close().timeout(deadline);
    final raw = await response.transform(utf8.decoder).join().timeout(deadline);
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    if (payload['error'] case final Map<String, dynamic> error) {
      throw FirebaseException(
        plugin: 'firebase_functions',
        code: (error['status'] as String? ?? 'UNKNOWN')
            .toLowerCase()
            .replaceAll('_', '-'),
        message: error['message'] as String?,
      );
    }
    final result = payload['result'] ?? payload['data'];
    if (result is Map<String, dynamic>) return result;
    throw const FormatException();
  } on TimeoutException {
    throw const FormatException(
      'The local store request timed out. Try again.',
    );
  } on IOException {
    throw const FormatException(
      'Could not reach the local store. Check the Firebase emulators.',
    );
  } finally {
    client.close(force: true);
  }
}
