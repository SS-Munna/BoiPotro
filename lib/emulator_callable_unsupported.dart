Future<Map<String, dynamic>> callEmulator(
  String host,
  String name,
  Map<String, dynamic> data, {
  required String? token,
}) async {
  throw const FormatException(
    'The local store is unavailable on this platform.',
  );
}
