import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'store.dart';

/// Collects everything the store keeps about the signed-in reader as JSON.
Future<Map<String, Object?>> collectMyData(Store store) async {
  final user = store.auth.currentUser;
  if (user == null) throw const FormatException('Log in to continue.');
  final db = store.db;
  final me = db.collection('users').doc(user.uid);

  Future<Map<String, Object?>?> one(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    try {
      final data = (await ref.get()).data();
      return data == null ? null : _plain(data) as Map<String, Object?>;
    } on FirebaseException {
      return null;
    }
  }

  Future<List<Object?>> many(Query<Map<String, dynamic>> query) async => [
    for (final doc in (await query.get()).docs)
      {'id': doc.id, ..._plain(doc.data()) as Map<String, Object?>},
  ];

  return {
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'account': {
      'uid': user.uid,
      'email': user.email,
      'displayName': user.displayName,
      'createdAt': user.metadata.creationTime?.toUtc().toIso8601String(),
    },
    'profile': await one(me),
    'readingSettings': await one(me.collection('settings').doc('reading')),
    'storeRole': await one(db.collection('access').doc(user.uid)),
    'staffApplication': await one(
      db.collection('staffApplications').doc(user.uid),
    ),
    'cart': await many(me.collection('cart')),
    'library': await many(me.collection('library')),
    'readingProgress': await many(me.collection('progress')),
    'bookmarks': await many(me.collection('bookmarks')),
    'orders': await many(
      db.collection('orders').where('uid', isEqualTo: user.uid).limit(500),
    ),
  };
}

Object? _plain(Object? value) => switch (value) {
  Timestamp time => time.toDate().toUtc().toIso8601String(),
  Blob _ => null,
  GeoPoint point => {'lat': point.latitude, 'lng': point.longitude},
  DocumentReference ref => ref.path,
  Map map => {
    for (final entry in map.entries) '${entry.key}': _plain(entry.value),
  },
  List list => [for (final item in list) _plain(item)],
  _ => value,
};

/// Asks where to save the reader's data and writes it there.
/// Returns false when the reader closes the save dialog.
Future<bool> downloadMyData(Store store) async {
  final data = await collectMyData(store);
  final bytes = Uint8List.fromList(
    utf8.encode(const JsonEncoder.withIndent('  ').convert(data)),
  );
  final day = DateTime.now().toIso8601String().substring(0, 10);
  final saved = await FilePicker.saveFile(
    fileName: 'boipotro-my-data-$day.json',
    bytes: bytes,
    mimeType: 'application/json',
    dialogTitle: 'Save your Boi Potro data',
  );
  return saved != null;
}

/// The online store has no server, so deletion is a locked request the owner
/// completes. Personal reading data the reader may delete is removed now.
Future<void> requestHostedDeletion(Store store, User user) async {
  final db = store.db;
  final me = db.collection('users').doc(user.uid);
  for (final name in ['cart', 'progress', 'bookmarks']) {
    final docs = await me.collection(name).get();
    for (final doc in docs.docs) {
      await doc.reference.delete();
    }
  }
  await me.collection('settings').doc('reading').delete();
  // Creating this request locks the account in the security rules at once.
  await db.collection('deletionJobs').doc(user.uid).set({
    'requestedAt': FieldValue.serverTimestamp(),
    'email': user.email ?? '',
  });
}
