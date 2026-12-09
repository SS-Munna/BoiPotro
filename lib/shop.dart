import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'hosted_commerce.dart';
import 'store.dart';

typedef Data = Map<String, dynamic>;

/// Readers' wanted count at which staff should reprint a sold-out book.
const restockTarget = 40;

/// Pre-loved copies: buyback pays 40% of the new price, resale is 60%.
const buybackShare = 40;
const resaleShare = 60;

/// Stock at or below this shows a low-stock warning to staff.
const lowStock = 5;

int percentOf(int poisha, int percent) => (poisha * percent) ~/ 100;

String _code(int length) {
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final random = Random.secure();
  return List.generate(
    length,
    (_) => letters[random.nextInt(letters.length)],
  ).join();
}

/// A random code such as `BP-7KQ2XM`, for single-use coupons and credit.
String randomCode([String prefix = 'BP']) => '$prefix-${_code(6)}';

/// A discount code. `kind` is percent, amount, delivery (free delivery) or
/// gift. `audience` is everyone, first (first print order) or reader (one
/// account, for store credit and chosen readers).
class Coupon {
  const Coupon({
    required this.code,
    required this.kind,
    this.value = 0,
    this.gift = '',
    this.minOrder = 0,
    this.audience = 'everyone',
    this.uid = '',
    this.limit = 1000,
    this.used = 0,
    this.active = true,
    this.startsAt,
    this.endsAt,
    this.note = '',
  });

  factory Coupon.fromMap(String code, Data data) => Coupon(
    code: code,
    kind: data['kind'] as String? ?? 'amount',
    value: (data['value'] as num?)?.toInt() ?? 0,
    gift: data['gift'] as String? ?? '',
    minOrder: (data['minOrder'] as num?)?.toInt() ?? 0,
    audience: data['audience'] as String? ?? 'everyone',
    uid: data['uid'] as String? ?? '',
    limit: (data['limit'] as num?)?.toInt() ?? 0,
    used: (data['used'] as num?)?.toInt() ?? 0,
    active: data['active'] == true,
    startsAt: (data['startsAt'] as Timestamp?)?.toDate(),
    endsAt: (data['endsAt'] as Timestamp?)?.toDate(),
    note: data['note'] as String? ?? '',
  );

  final String code, kind, gift, audience, uid, note;
  final int value, minOrder, limit, used;
  final bool active;
  final DateTime? startsAt, endsAt;

  bool get live {
    final now = DateTime.now();
    return active &&
        used < limit &&
        startsAt != null &&
        !startsAt!.isAfter(now) &&
        endsAt != null &&
        endsAt!.isAfter(now);
  }

  String get summary => switch (kind) {
    'percent' => '$value% off',
    'amount' => '${money(value)} off',
    'delivery' => 'Free delivery',
    'gift' => 'Free gift: $gift',
    _ => kind,
  };

  String get audienceLabel => switch (audience) {
    'first' => 'First order',
    'reader' => 'One reader',
    _ => 'Everyone',
  };

  /// Discount on [subtotal] in poisha (0 for delivery and gift coupons).
  int discountOn(int subtotal) => switch (kind) {
    'percent' => (subtotal * value) ~/ 100,
    'amount' => min(value, subtotal),
    _ => 0,
  };

  int deliveryOn() => kind == 'delivery' ? 0 : hostedDeliveryPoisha;

  Data toMap() => {
    'kind': kind,
    'value': value,
    if (kind == 'gift') 'gift': gift,
    'minOrder': minOrder,
    'audience': audience,
    if (audience == 'reader') 'uid': uid,
    'limit': limit,
    'used': used,
    'active': active,
    'startsAt': Timestamp.fromDate(startsAt!),
    'endsAt': Timestamp.fromDate(endsAt!),
    'note': note,
  };
}

/// A launch poster shown when the app opens.
class Campaign {
  const Campaign({
    required this.id,
    required this.headline,
    this.kicker = '',
    this.body = '',
    this.button = 'দেখুন · Shop now',
    this.tone = 'ink',
    this.bookId = '',
    this.coupon = '',
    this.frequency = 'daily',
    this.status = 'draft',
    this.startsAt,
    this.endsAt,
    this.views = 0,
    this.clicks = 0,
  });

  factory Campaign.fromMap(String id, Data data) => Campaign(
    id: id,
    headline: data['headline'] as String? ?? '',
    kicker: data['kicker'] as String? ?? '',
    body: data['body'] as String? ?? '',
    button: data['button'] as String? ?? 'দেখুন · Shop now',
    tone: data['tone'] as String? ?? 'ink',
    bookId: data['bookId'] as String? ?? '',
    coupon: data['coupon'] as String? ?? '',
    frequency: data['frequency'] as String? ?? 'daily',
    status: data['status'] as String? ?? 'draft',
    startsAt: (data['startsAt'] as Timestamp?)?.toDate(),
    endsAt: (data['endsAt'] as Timestamp?)?.toDate(),
    views: (data['views'] as num?)?.toInt() ?? 0,
    clicks: (data['clicks'] as num?)?.toInt() ?? 0,
  );

  final String id, headline, kicker, body, button, tone, bookId, coupon;
  final String frequency, status;
  final DateTime? startsAt, endsAt;
  final int views, clicks;

  bool get live {
    final now = DateTime.now();
    return status == 'live' &&
        (startsAt == null || !startsAt!.isAfter(now)) &&
        (endsAt == null || endsAt!.isAfter(now));
  }
}

class Review {
  const Review({
    required this.uid,
    required this.name,
    required this.rating,
    required this.text,
    this.spoiler = false,
    this.helpful = 0,
    this.verified = 'print',
    this.createdAt,
  });

  factory Review.fromMap(String uid, Data data) => Review(
    uid: uid,
    name: data['name'] as String? ?? 'Reader',
    rating: (data['rating'] as num?)?.toInt().clamp(1, 5) ?? 5,
    text: data['text'] as String? ?? '',
    spoiler: data['spoiler'] == true,
    helpful: (data['helpful'] as num?)?.toInt() ?? 0,
    verified: data['verified'] as String? ?? 'print',
    createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
  );

  final String uid, name, text, verified;
  final int rating, helpful;
  final bool spoiler;
  final DateTime? createdAt;
}

class Post {
  const Post({
    required this.id,
    required this.uid,
    required this.name,
    required this.kind,
    required this.text,
    this.bookId = '',
    this.bookTitle = '',
    this.price,
    this.condition = '',
    this.likes = 0,
    this.replies = 0,
    this.status = 'open',
    this.createdAt,
  });

  factory Post.fromMap(String id, Data data) => Post(
    id: id,
    uid: data['uid'] as String? ?? '',
    name: data['name'] as String? ?? 'Reader',
    kind: data['kind'] as String? ?? 'talk',
    text: data['text'] as String? ?? '',
    bookId: data['bookId'] as String? ?? '',
    bookTitle: data['bookTitle'] as String? ?? '',
    price: (data['price'] as num?)?.toInt(),
    condition: data['condition'] as String? ?? '',
    likes: (data['likes'] as num?)?.toInt() ?? 0,
    replies: (data['replies'] as num?)?.toInt() ?? 0,
    status: data['status'] as String? ?? 'open',
    createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
  );

  final String id, uid, name, kind, text, bookId, bookTitle, condition, status;
  final int? price;
  final int likes, replies;
  final DateTime? createdAt;
}

/// A checked second-hand copy the shop bought back and resells.
class PrelovedCopy {
  const PrelovedCopy({
    required this.id,
    required this.bookId,
    required this.title,
    required this.price,
    required this.condition,
    this.status = 'available',
  });

  factory PrelovedCopy.fromMap(String id, Data data) => PrelovedCopy(
    id: id,
    bookId: data['bookId'] as String? ?? '',
    title: data['title'] as String? ?? '',
    price: (data['price'] as num?)?.toInt() ?? 0,
    condition: data['condition'] as String? ?? 'good',
    status: data['status'] as String? ?? 'available',
  );

  final String id, bookId, title, condition, status;
  final int price;
}

String conditionLabel(String condition) => switch (condition) {
  'like-new' => 'Like new',
  'worn' => 'Well read',
  _ => 'Good',
};

String timeAgo(DateTime? time) {
  if (time == null) return 'just now';
  final gap = DateTime.now().difference(time);
  if (gap.inMinutes < 1) return 'just now';
  if (gap.inHours < 1) return '${gap.inMinutes}m';
  if (gap.inDays < 1) return '${gap.inHours}h';
  if (gap.inDays < 30) return '${gap.inDays}d';
  return '${time.day}/${time.month}/${time.year}';
}

/// Firestore access for wishlist, demand, reviews, coupons, campaigns, the
/// home settings, আড্ডা and buyback. Every write here is checked by the
/// security rules (see firestore.online.rules).
class Shop {
  Shop(this.store);
  final Store store;

  FirebaseFirestore get db => store.db;
  String? get uid => store.auth.currentUser?.uid;
  String get _uid {
    final id = uid;
    if (id == null) throw const FormatException('Sign in to continue.');
    return id;
  }

  String get displayName {
    final user = store.auth.currentUser;
    final name = user?.displayName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final email = user?.email ?? '';
    return email.contains('@') ? email.split('@').first : 'Reader';
  }

  DocumentReference<Data> _user(String collection, String id) =>
      db.collection('users').doc(_uid).collection(collection).doc(id);

  // ---------------------------------------------------------------- home
  DocumentReference<Data> get homeSettings =>
      db.collection('settings').doc('home');

  Stream<Data> home() => homeSettings.snapshots().map((s) => s.data() ?? {});

  Future<void> setWeekPick(String bookId, String note) => homeSettings.set({
    'weekPickId': bookId,
    'weekPickNote': note,
    'updatedAt': FieldValue.serverTimestamp(),
  });

  // ---------------------------------------------------------------- wishlist
  Stream<Set<String>> wishlistIds() {
    final id = uid;
    if (id == null) return Stream.value(const {});
    return db
        .collection('users')
        .doc(id)
        .collection('wishlist')
        .snapshots()
        .map((s) => {for (final d in s.docs) d.id});
  }

  Stream<List<Data>> wishlist() => db
      .collection('users')
      .doc(_uid)
      .collection('wishlist')
      .orderBy('savedAt', descending: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) d.data()..['id'] = d.id]);

  Future<void> save(Book book, {bool wanted = false}) =>
      _user('wishlist', book.id).set({
        'title': book.title,
        'priceAtSave': book.priceFor(wished: true) ?? book.ebookPrice ?? 0,
        'wanted': wanted,
        'savedAt': FieldValue.serverTimestamp(),
      });

  Future<void> unsave(String bookId) => _user('wishlist', bookId).delete();

  /// How many readers saved each book (staff only).
  Future<Map<String, int>> wishlistCounts() async {
    final all = await db.collectionGroup('wishlist').get();
    final counts = <String, int>{};
    for (final doc in all.docs) {
      counts[doc.id] = (counts[doc.id] ?? 0) + 1;
    }
    return counts;
  }

  // ---------------------------------------------------------------- demand
  DocumentReference<Data> demandDoc(String bookId) =>
      db.collection('demand').doc(bookId);

  Stream<Data?> demand(String bookId) =>
      demandDoc(bookId).snapshots().map((s) => s.data());

  Stream<bool> wants(String bookId) {
    final id = uid;
    if (id == null) return Stream.value(false);
    return demandDoc(bookId)
        .collection('wants')
        .doc(id)
        .snapshots()
        .map((s) => s.exists);
  }

  /// Adds or removes this reader's "I want this" for a sold-out book.
  Future<void> setWant(Book book, bool want) async {
    final me = _uid;
    final ref = demandDoc(book.id);
    final mine = ref.collection('wants').doc(me);
    await db.runTransaction((tx) async {
      final current = await tx.get(ref);
      final has = (await tx.get(mine)).exists;
      if (has == want) return;
      final count = (current.data()?['count'] as num?)?.toInt() ?? 0;
      final next = want ? count + 1 : count - 1;
      tx.set(ref, {
        'title': book.title,
        'count': next,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (want) {
        tx.set(mine, {'createdAt': FieldValue.serverTimestamp()});
      } else {
        tx.delete(mine);
      }
    });
    if (want) await save(book, wanted: true);
  }

  Stream<List<Data>> demandBoard() => db
      .collection('demand')
      .orderBy('count', descending: true)
      .limit(60)
      .snapshots()
      .map((s) => [for (final d in s.docs) d.data()..['id'] = d.id]);

  // ---------------------------------------------------------------- reviews
  CollectionReference<Data> reviews(String bookId) =>
      db.collection('books').doc(bookId).collection('reviews');

  Stream<List<Review>> reviewList(String bookId) =>
      reviews(bookId)
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .map((s) => [for (final d in s.docs) Review.fromMap(d.id, d.data())]);

  /// Proof that this reader bought the book: their e-book, or a print or
  /// pre-loved order that was not cancelled. Returns null when not a buyer.
  Future<Data?> purchaseProof(String bookId) async {
    final me = uid;
    if (me == null) return null;
    final owned = await db
        .collection('users')
        .doc(me)
        .collection('library')
        .doc(bookId)
        .get();
    if (owned.exists) return {'verified': 'ebook'};
    final orders = await db
        .collection('orders')
        .where('uid', isEqualTo: me)
        .orderBy('createdAt', descending: true)
        .limit(50)
        .get();
    for (final order in orders.docs) {
      final data = order.data();
      if (data['status'] == 'cancelled' || data['kind'] == 'ebook') continue;
      final items = List<Map>.from(data['items'] as List? ?? const []);
      final index = items.indexWhere((item) => item['bookId'] == bookId);
      if (index >= 0 && index < 3) {
        return {'verified': 'print', 'orderId': order.id};
      }
    }
    return null;
  }

  Future<void> writeReview(
    String bookId, {
    required int rating,
    required String text,
    required bool spoiler,
    required Data proof,
  }) async {
    final ref = reviews(bookId).doc(_uid);
    final existing = await ref.get();
    await ref.set({
      'uid': _uid,
      'name': displayName,
      'rating': rating,
      'text': text.trim(),
      'spoiler': spoiler,
      'helpful': (existing.data()?['helpful'] as num?)?.toInt() ?? 0,
      'verified': proof['verified'],
      if (proof['orderId'] != null) 'orderId': proof['orderId'],
      'createdAt': existing.exists
          ? existing.data()!['createdAt']
          : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteReview(String bookId) =>
      reviews(bookId).doc(_uid).delete();

  Future<void> markHelpful(String bookId, String author) async {
    final me = _uid;
    final review = reviews(bookId).doc(author);
    final vote = review.collection('helpful').doc(me);
    await db.runTransaction((tx) async {
      final current = await tx.get(review);
      if ((await tx.get(vote)).exists || !current.exists) return;
      tx.update(review, {
        'helpful': ((current.data()!['helpful'] as num?)?.toInt() ?? 0) + 1,
      });
      tx.set(vote, {'createdAt': FieldValue.serverTimestamp()});
    });
  }

  /// Sends a review to the moderation queue (uses the shared report queue).
  Future<void> reportReview(String bookId, Review review, String reason) async {
    final me = _uid;
    final report = db.collection('reports').doc();
    final batch = db.batch()
      ..set(report, {
        'uid': me,
        'reason': 'Review by ${review.name}: $reason',
        'text': review.text.length > 1500
            ? review.text.substring(0, 1500)
            : review.text,
        'bookId': bookId,
        'status': 'open',
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(db.collection('reportThrottle').doc(me), {
        'reportId': report.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    await batch.commit();
  }

  // ---------------------------------------------------------------- coupons
  Future<Coupon?> coupon(String code) async {
    final clean = code.trim().toUpperCase();
    if (!RegExp(r'^[A-Z0-9-]{3,24}$').hasMatch(clean)) return null;
    final snapshot = await db.collection('coupons').doc(clean).get();
    final data = snapshot.data();
    return data == null ? null : Coupon.fromMap(clean, data);
  }

  /// Why [coupon] cannot be used for [subtotal], or null when it can.
  Future<String?> couponProblem(Coupon coupon, int subtotal) async {
    if (!coupon.live) return 'This code has ended or was used up.';
    if (subtotal < coupon.minOrder) {
      return 'Add ${money(coupon.minOrder - subtotal)} more to use ${coupon.code}.';
    }
    if (coupon.audience == 'reader' && coupon.uid != uid) {
      return 'This code belongs to another account.';
    }
    final used = await _user('coupons', coupon.code).get();
    if (used.exists) return 'You already used ${coupon.code}.';
    if (coupon.audience == 'first') {
      final ordered = await db.collection('orderThrottle').doc(_uid).get();
      if (ordered.exists) return '${coupon.code} is for a first order.';
    }
    return null;
  }

  Stream<List<Coupon>> coupons() => db
      .collection('coupons')
      .orderBy('endsAt', descending: true)
      .limit(200)
      .snapshots()
      .map((s) => [for (final d in s.docs) Coupon.fromMap(d.id, d.data())]);

  Future<void> saveCoupon(Coupon coupon) => db
      .collection('coupons')
      .doc(coupon.code)
      .set({...coupon.toMap(), 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> setCouponActive(String code, bool active) => db
      .collection('coupons')
      .doc(code)
      .update({'active': active, 'updatedAt': FieldValue.serverTimestamp()});

  /// Creates [count] single-use codes sharing one offer, in small batches.
  Future<List<String>> generateCoupons(Coupon template, int count) async {
    final codes = <String>[];
    for (var start = 0; start < count; start += 10) {
      final batch = db.batch();
      for (var i = start; i < min(count, start + 10); i++) {
        final code = randomCode(template.code);
        codes.add(code);
        batch.set(db.collection('coupons').doc(code), {
          ...Coupon(
            code: code,
            kind: template.kind,
            value: template.value,
            gift: template.gift,
            minOrder: template.minOrder,
            audience: 'everyone',
            limit: 1,
            startsAt: template.startsAt,
            endsAt: template.endsAt,
            note: template.note,
          ).toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
    return codes;
  }

  // ---------------------------------------------------------------- discounts
  Stream<List<Data>> discounts() => db
      .collection('discounts')
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => [for (final d in s.docs) d.data()..['id'] = d.id]);

  /// Saves a discount and writes its sale price onto each matching book.
  /// When books already carry a bigger live discount, that one wins. Prices
  /// never drop below half the list price.
  Future<int> applyDiscount({
    required String name,
    required String scope,
    required String scopeValue,
    required List<Book> books,
    required SaleSpec spec,
  }) async {
    final ref = db.collection('discounts').doc();
    await ref.set({
      'name': name,
      'scope': scope,
      'scopeValue': scopeValue,
      'kind': spec.kind,
      'word': spec.word,
      'percent': spec.percent,
      'amount': spec.amount,
      'startsAt': Timestamp.fromDate(spec.startsAt),
      'endsAt': Timestamp.fromDate(spec.endsAt),
      'bookIds': [for (final b in books.take(400)) b.id],
      'active': true,
      'createdBy': _uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    var applied = 0;
    for (final book in books) {
      final list = book.printPrice;
      if (list == null) continue;
      final price = spec.priceFor(list);
      if (price >= list) continue;
      if (book.onSale && book.salePrice! <= price) continue;
      await db.collection('books').doc(book.id).update({
        'salePrice': price,
        'saleKind': spec.kind,
        'saleWord': spec.word,
        'saleStarts': Timestamp.fromDate(spec.startsAt),
        'saleEnds': Timestamp.fromDate(spec.endsAt),
        'saleId': ref.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      applied++;
    }
    return applied;
  }

  /// Ends a discount and removes its price from books still carrying it.
  Future<void> endDiscount(String id, List<Book> books) async {
    for (final book in books.where((b) => b.saleId == id)) {
      await db.collection('books').doc(book.id).update({
        'salePrice': FieldValue.delete(),
        'saleKind': FieldValue.delete(),
        'saleWord': FieldValue.delete(),
        'saleStarts': FieldValue.delete(),
        'saleEnds': FieldValue.delete(),
        'saleId': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await db.collection('discounts').doc(id).update({'active': false});
  }

  // ---------------------------------------------------------------- stock
  Future<void> setStock(String bookId, int stock) => db
      .collection('books')
      .doc(bookId)
      .update({'printStock': stock, 'updatedAt': FieldValue.serverTimestamp()});

  /// Descriptions bundled with the app (assets/book-details.json), by book id.
  Future<Map<String, String>> bundledDescriptions() async {
    final raw = await rootBundle.loadString('assets/book-details.json');
    return Map<String, String>.from(jsonDecode(raw) as Map);
  }

  /// Books whose shop description differs from the bundled one.
  Future<List<({String id, String title})>> staleDescriptions() async {
    final notes = await bundledDescriptions();
    final books = await db.collection('books').get();
    return [
      for (final doc in books.docs)
        if (notes[doc.id] != null && doc.data()['description'] != notes[doc.id])
          (id: doc.id, title: doc.data()['title'] as String? ?? doc.id),
    ];
  }

  /// Copies the bundled descriptions into the shop; returns how many changed.
  Future<int> refreshDescriptions() async {
    final notes = await bundledDescriptions();
    final stale = await staleDescriptions();
    for (final book in stale) {
      await db.collection('books').doc(book.id).update({
        'description': notes[book.id],
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    return stale.length;
  }

  /// Copies sold per book over the last [days] days, from print orders.
  Future<Map<String, int>> recentSales({int days = 30}) async {
    final since = DateTime.now().subtract(Duration(days: days));
    final orders = await db
        .collection('orders')
        .where('kind', isEqualTo: 'print')
        .orderBy('createdAt', descending: true)
        .limit(400)
        .get();
    final sold = <String, int>{};
    for (final order in orders.docs) {
      final data = order.data();
      final created = (data['createdAt'] as Timestamp?)?.toDate();
      if (created == null || created.isBefore(since)) continue;
      if (data['status'] == 'cancelled') continue;
      for (final item in List<Map>.from(data['items'] as List? ?? const [])) {
        final id = item['bookId'] as String;
        sold[id] = (sold[id] ?? 0) + ((item['quantity'] as num?)?.toInt() ?? 0);
      }
    }
    return sold;
  }

  // ---------------------------------------------------------------- campaigns
  Stream<List<Campaign>> campaigns() => db
      .collection('campaigns')
      .orderBy('updatedAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => [for (final d in s.docs) Campaign.fromMap(d.id, d.data())]);

  Future<List<Campaign>> liveCampaigns() async {
    final snapshot = await db
        .collection('campaigns')
        .where('status', isEqualTo: 'live')
        .limit(10)
        .get();
    return [for (final d in snapshot.docs) Campaign.fromMap(d.id, d.data())]
        .where((c) => c.live)
        .toList();
  }

  Future<void> saveCampaign(String? id, Data data) {
    final ref = id == null
        ? db.collection('campaigns').doc()
        : db.collection('campaigns').doc(id);
    return ref.set({
      ...data,
      if (id == null) 'views': 0,
      if (id == null) 'clicks': 0,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> countCampaign(String id, String field) => db
      .collection('campaigns')
      .doc(id)
      .update({field: FieldValue.increment(1)});

  /// When this reader last saw [id], or null.
  Future<DateTime?> seenCampaign(String id) async {
    final me = uid;
    if (me == null) return null;
    final seen = await db
        .collection('users')
        .doc(me)
        .collection('seen')
        .doc(id)
        .get();
    return (seen.data()?['at'] as Timestamp?)?.toDate();
  }

  Future<void> markCampaignSeen(String id) async {
    if (uid == null) return;
    await _user('seen', id).set({'at': FieldValue.serverTimestamp()});
  }

  // ---------------------------------------------------------------- আড্ডা
  Stream<List<Post>> posts({String? kind}) {
    Query<Data> query = db
        .collection('posts')
        .orderBy('createdAt', descending: true)
        .limit(80);
    return query.snapshots().map(
      (s) => [for (final d in s.docs) Post.fromMap(d.id, d.data())]
          .where(
            // Deleted by the writer (closed) or by staff (removed).
            (p) =>
                p.status != 'removed' &&
                p.status != 'closed' &&
                (kind == null || p.kind == kind),
          )
          .toList(),
    );
  }

  Future<void> createPost({
    required String kind,
    required String text,
    Book? book,
    int? price,
    String condition = '',
  }) => db.collection('posts').add({
    'uid': _uid,
    'name': displayName,
    'kind': kind,
    'text': text.trim(),
    if (book != null) 'bookId': book.id,
    if (book != null) 'bookTitle': book.title,
    if (kind == 'sale' && price != null) 'price': price,
    if (kind == 'sale') 'condition': condition,
    'likes': 0,
    'replies': 0,
    'status': 'open',
    'createdAt': FieldValue.serverTimestamp(),
  });

  Stream<bool> liked(String postId) {
    final me = uid;
    if (me == null) return Stream.value(false);
    return db
        .collection('posts')
        .doc(postId)
        .collection('likes')
        .doc(me)
        .snapshots()
        .map((s) => s.exists);
  }

  Future<void> toggleLike(String postId) async {
    final me = _uid;
    final post = db.collection('posts').doc(postId);
    final mine = post.collection('likes').doc(me);
    await db.runTransaction((tx) async {
      final current = await tx.get(post);
      final has = (await tx.get(mine)).exists;
      final likes = (current.data()?['likes'] as num?)?.toInt() ?? 0;
      tx.update(post, {'likes': has ? likes - 1 : likes + 1});
      if (has) {
        tx.delete(mine);
      } else {
        tx.set(mine, {'createdAt': FieldValue.serverTimestamp()});
      }
    });
  }

  Stream<List<Data>> replies(String postId) => db
      .collection('posts')
      .doc(postId)
      .collection('replies')
      .orderBy('createdAt')
      .limit(100)
      .snapshots()
      .map((s) => [for (final d in s.docs) d.data()..['id'] = d.id]);

  Future<void> reply(
    String postId,
    String text, {
    bool interested = false,
  }) async {
    final post = db.collection('posts').doc(postId);
    final reply = post.collection('replies').doc();
    await db.runTransaction((tx) async {
      final current = await tx.get(post);
      tx.update(post, {
        'replies': ((current.data()?['replies'] as num?)?.toInt() ?? 0) + 1,
      });
      tx.set(reply, {
        'uid': _uid,
        'name': displayName,
        'text': text.trim(),
        'interested': interested,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> setPostStatus(String postId, String status) =>
      db.collection('posts').doc(postId).update({'status': status});

  // ---------------------------------------------------------------- buyback
  Stream<List<Data>> myBuybacks() => db
      .collection('buyback')
      .where('uid', isEqualTo: _uid)
      .limit(50)
      .snapshots()
      .map(
        (s) => [for (final d in s.docs) d.data()..['id'] = d.id]
          ..sort(
            (a, b) =>
                ((b['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0)
                    .compareTo(
                      (a['createdAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                          0,
                    ),
          ),
      );

  Stream<List<Data>> buybackQueue() => db
      .collection('buyback')
      .where('status', isEqualTo: 'submitted')
      .limit(100)
      .snapshots()
      .map((s) => [for (final d in s.docs) d.data()..['id'] = d.id]);

  Future<void> requestBuyback(
    Book book, {
    required String condition,
    required String payout,
  }) => db.collection('buyback').add({
    'uid': _uid,
    'name': displayName,
    'bookId': book.id,
    'title': book.title,
    'condition': condition,
    'offer': percentOf(book.printPrice!, buybackShare),
    'payout': payout,
    'status': 'submitted',
    'createdAt': FieldValue.serverTimestamp(),
  });

  /// Accepts a buyback: lists the copy as pre-loved at 60% and pays the
  /// reader with a single-use store-credit code or a demo bKash payout.
  Future<String> acceptBuyback(Data request, Book book) async {
    final id = request['id'] as String;
    final payout = request['payout'] as String;
    final offer = (request['offer'] as num).toInt();
    final credit = payout == 'credit' ? randomCode('CREDIT') : null;
    final batch = db.batch()
      ..set(db.collection('preloved').doc(id), {
        'bookId': book.id,
        'title': book.title,
        'price': percentOf(book.printPrice!, resaleShare),
        'condition': request['condition'],
        'status': 'available',
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..update(db.collection('buyback').doc(id), {
        'status': 'accepted',
        'decidedBy': _uid,
        'decidedAt': FieldValue.serverTimestamp(),
        'credit': ?credit,
        if (credit == null) 'paymentRef': demoPaymentRef(),
      });
    if (credit != null) {
      final now = DateTime.now();
      batch.set(db.collection('coupons').doc(credit), {
        ...Coupon(
          code: credit,
          kind: 'amount',
          value: offer,
          audience: 'reader',
          uid: request['uid'] as String,
          limit: 1,
          startsAt: now.subtract(const Duration(minutes: 5)),
          endsAt: now.add(const Duration(days: 365)),
          note: 'Store credit for ${book.title}',
        ).toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    return credit ?? 'bKash (demo)';
  }

  Future<void> rejectBuyback(String id) =>
      db.collection('buyback').doc(id).update({
        'status': 'rejected',
        'decidedBy': _uid,
        'decidedAt': FieldValue.serverTimestamp(),
      });

  Stream<List<PrelovedCopy>> preloved(String bookId) => db
      .collection('preloved')
      .where('bookId', isEqualTo: bookId)
      .where('status', isEqualTo: 'available')
      .limit(10)
      .snapshots()
      .map(
        (s) => [for (final d in s.docs) PrelovedCopy.fromMap(d.id, d.data())],
      );

  Stream<List<PrelovedCopy>> prelovedShelf() => db
      .collection('preloved')
      .where('status', isEqualTo: 'available')
      .limit(20)
      .snapshots()
      .map(
        (s) => [for (final d in s.docs) PrelovedCopy.fromMap(d.id, d.data())],
      );
}

/// How a discount prices one book.
class SaleSpec {
  const SaleSpec({
    required this.kind,
    required this.word,
    required this.startsAt,
    required this.endsAt,
    this.percent = 0,
    this.amount = 0,
  });

  final String kind, word;
  final int percent, amount;
  final DateTime startsAt, endsAt;

  /// Sale price in poisha, rounded down to whole taka and never below half.
  int priceFor(int list) {
    final off = percent > 0 ? percentOf(list, percent) : amount;
    final floor = (list + 1) ~/ 2;
    final price = ((list - off) ~/ 100) * 100;
    return max(floor, price);
  }
}
