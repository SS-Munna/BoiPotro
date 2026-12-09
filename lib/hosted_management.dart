import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'store.dart';

/// Firestore rules authorize each operation against the current user's UID.
class HostedManagement {
  const HostedManagement(this.store);

  final Store store;
  FirebaseFirestore get _db => store.db;
  String get _uid =>
      store.auth.currentUser?.uid ??
      (throw const FormatException('Log in to continue.'));
  FieldValue get _now => FieldValue.serverTimestamp();

  /// An append-only audit entry, written in the same commit as the action.
  DocumentReference<Map<String, dynamic>> get _auditEntry =>
      _db.collection('audit').doc();
  Map<String, dynamic> _audit(
    String action,
    String target, {
    Object? from,
    Object? to,
  }) => {
    'actorUid': _uid,
    'action': action,
    'target': target,
    if (from != null) 'from': '$from',
    if (to != null) 'to': '$to',
    'createdAt': _now,
  };

  Future<Uint8List?> cover(String path) async {
    final value = (await _db.doc(path).get()).data()?['bytes'];
    return value is Blob ? value.bytes : null;
  }

  Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> data,
  ) async {
    switch (name) {
      case 'saveBook':
        return _saveBook(data);
      case 'setBookStatus':
        final status = data['status'];
        final bookId = data['bookId'] as String;
        final batch = _db.batch()
          ..update(_db.collection('books').doc(bookId), {
            'status': status,
            'updatedAt': _now,
            if (status == 'published') 'publishedAt': _now,
          })
          ..set(_auditEntry, _audit('book-status', bookId, to: status));
        await batch.commit();
        return {'status': status};
      case 'saveCategory':
        final title = (data['name'] as String).trim();
        final key =
            data['id'] as String? ??
            base64Url
                .encode(utf8.encode(title.toLowerCase()))
                .replaceAll('=', '');
        final category = _db.collection('categories').doc(key);
        await _db.runTransaction((tx) async {
          final old = await tx.get(category);
          if (data['id'] == null && old.exists) {
            throw const FormatException('That category already exists.');
          }
          tx.set(category, {
            'name': title,
            'active': data['active'],
            'updatedAt': _now,
            'createdAt': old.data()?['createdAt'] ?? _now,
          });
          tx.set(
            _auditEntry,
            _audit(
              'category-save',
              key,
              to: data['active'] == true ? 'active' : 'hidden',
            ),
          );
        });
        return {'id': key};
      case 'applyStaff':
        final profile = await _db.collection('users').doc(_uid).get();
        await _db.collection('staffApplications').doc(_uid).set({
          'uid': _uid,
          'displayName': profile.data()?['displayName'] ?? '',
          'email': store.auth.currentUser!.email ?? '',
          'motivation': data['motivation'],
          'status': 'pending',
          'submittedAt': _now,
          'updatedAt': _now,
        });
        return {'status': 'pending'};
      case 'withdrawStaff':
        await _db.collection('staffApplications').doc(_uid).update({
          'status': 'withdrawn',
          'updatedAt': _now,
        });
        return {'status': 'withdrawn'};
      case 'setStaffStatus':
        final uid = data['uid'] as String;
        final status = data['status'] as String;
        final batch = _db.batch();
        batch.update(_db.collection('staffApplications').doc(uid), {
          'status': status,
          'updatedAt': _now,
          'reviewedBy': _uid,
        });
        if (status != 'rejected') {
          batch.set(_db.collection('access').doc(uid), {
            'role': status == 'revoked' ? 'customer' : 'staff',
            'suspended': status == 'suspended',
            'updatedAt': _now,
          });
        }
        batch.set(_auditEntry, _audit('staff-status', uid, to: status));
        await batch.commit();
        return {'uid': uid, 'status': status};
      case 'setCustomerSuspended':
        final customer = data['uid'] as String;
        final batch = _db.batch()
          ..set(_db.collection('access').doc(customer), {
            'role': 'customer',
            'suspended': data['suspended'],
            'updatedAt': _now,
          })
          ..set(
            _auditEntry,
            _audit(
              'customer-status',
              customer,
              to: data['suspended'] == true ? 'suspended' : 'active',
            ),
          );
        await batch.commit();
        return {'suspended': data['suspended']};
      case 'adminCustomers':
        return _customers(data['pageToken'] as String?);
      case 'adminSummary':
        return _summary();
      case 'submitReport':
        final doc = _db.collection('reports').doc();
        final batch = _db.batch();
        batch.set(_db.collection('reportThrottle').doc(_uid), {
          'reportId': doc.id,
          'updatedAt': _now,
        });
        batch.set(doc, {
          'uid': _uid,
          'reason': data['reason'],
          'text': data['text'] ?? '',
          'bookId': data['bookId'],
          'status': 'open',
          'createdAt': _now,
        });
        await batch.commit();
        return {'reportId': doc.id};
      case 'resolveReport':
        final reportId = data['reportId'] as String;
        final batch = _db.batch()
          ..update(_db.collection('reports').doc(reportId), {
            'status': 'resolved',
            'resolvedAt': _now,
          })
          ..set(
            _auditEntry,
            _audit('report-resolve', reportId, to: 'resolved'),
          );
        await batch.commit();
        return {'status': 'resolved'};
      default:
        throw const FormatException('This operation needs the store service.');
    }
  }

  Future<Map<String, dynamic>> _saveBook(Map<String, dynamic> data) async {
    final book = _db.collection('books').doc(data['bookId'] as String);
    final cover = data['coverBytes'] as Uint8List?;
    final text = data['editionText'] as String?;
    // Null means the editor left the excerpt permission unchanged.
    final assistant = data['assistantAllowed'] as bool?;
    final coverRef = cover == null
        ? null
        : _db.collection('catalogueCovers').doc();
    final edition = text == null
        ? null
        : _db.collection('bookFiles').doc(book.id).collection('versions').doc();
    return _db.runTransaction((tx) async {
      final previous = (await tx.get(book)).data();
      final version = edition?.id ?? previous?['digitalVersion'];
      if (data['ebookPrice'] != null && version == null) {
        throw const FormatException(
          'Choose a text file for this digital edition.',
        );
      }
      if (previous != null &&
          (previous['printStock'] ?? 0) != data['expectedPrintStock']) {
        throw const FormatException(
          'Stock changed. Reopen this title before saving.',
        );
      }
      // Sales change only stock, so this catches another editor's save.
      final seen = data['expectedUpdatedAt'];
      final saved =
          (previous?['updatedAt'] as Timestamp?)?.millisecondsSinceEpoch;
      if (previous != null && seen != null && seen != saved) {
        throw const FormatException(
          'Someone else changed this book. Reopen it before saving.',
        );
      }
      final status = data['publish'] == true
          ? 'published'
          : previous?['status'] ?? 'draft';
      final priorDate = previous?['publishedAt'];
      final publicationTime =
          previous?['status'] == 'published' && priorDate != null
          ? priorDate
          : _now;
      if (coverRef != null && cover != null) {
        tx.set(coverRef, {'bookId': book.id, 'bytes': Blob(cover)});
      }
      if (edition != null && text != null) {
        tx.set(edition, {'text': text, 'assistantAllowed': assistant ?? false});
      } else if (assistant != null && version is String) {
        tx.update(
          _db
              .collection('bookFiles')
              .doc(book.id)
              .collection('versions')
              .doc(version),
          {'assistantAllowed': assistant},
        );
      }
      tx.set(book, {
        for (final field in [
          'title',
          'author',
          'alias',
          'authorBio',
          'description',
          'language',
          'genres',
          'rights',
          'printPrice',
          'ebookPrice',
          'printStock',
        ])
          field: data[field],
        'status': status,
        'readingGuide': data['readingGuide'] as String? ?? '',
        'hasEbook': data['ebookPrice'] != null && version != null,
        if (assistant != null || edition != null)
          'assistantAllowed': assistant ?? false,
        'digitalVersion': ?version,
        if (coverRef != null) 'coverPath': coverRef.path,
        'createdAt': previous?['createdAt'] ?? _now,
        'updatedAt': _now,
        if (status == 'published') 'publishedAt': publicationTime,
      }, SetOptions(merge: true));
      tx.set(
        _auditEntry,
        _audit(
          previous == null ? 'book-create' : 'book-save',
          book.id,
          from: previous?['status'],
          to: status,
        ),
      );
      return {'bookId': book.id, 'status': status};
    });
  }

  Future<Map<String, dynamic>> _customers(String? cursor) async {
    Query<Map<String, dynamic>> query = _db
        .collection('users')
        .orderBy(FieldPath.documentId)
        .limit(50);
    if (cursor != null) query = query.startAfter([cursor]);
    final docs = (await query.get()).docs;
    final customers = await Future.wait(
      docs.map((doc) async {
        final access = (await _db.collection('access').doc(doc.id).get())
            .data();
        return {
          'uid': doc.id,
          'displayName': doc.data()['displayName'],
          'role': access?['role'] ?? 'customer',
          'suspended': access?['suspended'] == true,
        };
      }),
    );
    return {
      'customers': customers,
      if (docs.length == 50) 'nextPageToken': docs.last.id,
    };
  }

  Future<Map<String, dynamic>> _summary() async {
    final books = _db.collection('books');
    final orders = _db.collection('orders');
    final figures = await Future.wait<int>([
      books.count().get().then((s) => s.count ?? 0),
      _db.collection('users').count().get().then((s) => s.count ?? 0),
      orders.count().get().then((s) => s.count ?? 0),
      _db
          .collection('staffApplications')
          .where('status', isEqualTo: 'pending')
          .count()
          .get()
          .then((s) => s.count ?? 0),
      _db.collection('deletionJobs').count().get().then((s) => s.count ?? 0),
      books
          .aggregate(sum('printStock'))
          .get()
          .then((s) => s.getSum('printStock')?.toInt() ?? 0),
      orders
          .where('status', isEqualTo: 'delivered')
          .aggregate(sum('subtotal'))
          .get()
          .then((s) => s.getSum('subtotal')?.toInt() ?? 0),
    ]);
    return {
      'books': figures[0],
      'customers': figures[1],
      'orders': figures[2],
      'pendingApplications': figures[3],
      'deletionRequests': figures[4],
      'physicalStock': figures[5],
      'sales': figures[6],
    };
  }
}
