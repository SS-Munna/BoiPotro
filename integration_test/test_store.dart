import 'dart:io';
import 'dart:ui' as ui;

import 'package:boipotro/store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const hostedQa = bool.fromEnvironment('QA_HOSTED');

Future<Store> connectForTest() async {
  if (!hostedQa) return Store.connect();
  const host = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  final app = await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'demo-local-key',
      appId: '1:1234567890:android:0123456789abcdef',
      messagingSenderId: '1234567890',
      projectId: 'demo-boipotro-hosted',
    ),
  );
  final auth = FirebaseAuth.instanceFor(app: app);
  await auth.useAuthEmulator(host, 18602, automaticHostMapping: false);
  final db = FirebaseFirestore.instanceFor(app: app);
  db.useFirestoreEmulator(host, 18601, automaticHostMapping: false);
  return Store(
    db: db,
    auth: auth,
    functions: FirebaseFunctions.instanceFor(app: app),
    storage: null,
    demo: false,
    onlineDemo: true,
  );
}

Future<void> captureScreen(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('QA_SCREENSHOTS')) return;
  await tester.pump(const Duration(milliseconds: 350));
  final boundary = tester.allRenderObjects
      .whereType<RenderRepaintBoundary>()
      .where(
        (b) =>
            b.size == tester.view.physicalSize / tester.view.devicePixelRatio,
      )
      .firstOrNull;
  if (boundary == null) return;
  final image = await boundary.toImage(pixelRatio: 1.5);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes != null) {
      await File('${Directory.systemTemp.path}/boipotro-qa-$name.png')
          .writeAsBytes(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
    }
  } finally {
    image.dispose();
  }
}
