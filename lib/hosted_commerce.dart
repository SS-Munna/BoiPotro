import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show mapEquals;

import 'store.dart';

const hostedCheckoutLimit = 3;
const hostedDeliveryPoisha = 6000;
const hostedCommerceActions = {
  'checkoutPrint',
  'checkoutPreloved',
  'cancelPrintOrder',
  'setOrderStatus',
  'purchaseDemoEbook',
  'readEbook',
};

typedef _Data = Map<String, dynamic>;

/// How a reader pays. bKash and SSLCommerz are simulated in this university
/// demo: the app records a demo transaction and no money moves.
enum PaymentMethod {
  cashOnDelivery('cash-on-delivery', 'Cash on delivery'),
  bkash('bkash', 'bKash'),
  sslcommerz('sslcommerz', 'SSLCommerz');

  const PaymentMethod(this.id, this.label);
  final String id;
  final String label;

  bool get online => this != cashOnDelivery;

  static PaymentMethod from(Object? id) => values.firstWhere(
    (method) => method.id == id,
    orElse: () => cashOnDelivery,
  );
}

/// A demo transaction reference, shaped like a gateway ID.
String demoPaymentRef() {
  final random = Random.secure();
  final hex = List.generate(
    6,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join().toUpperCase();
  return 'DEMO-$hex';
}

/// Payment state after an order moves to [next].
String? paymentAfter(Map<String, dynamic> order, String next) {
  final current = order['paymentStatus'] as String?;
  if (next == 'cancelled' && current == 'paid') return 'refunded';
  if (next == 'delivered' &&
      order['payment'] == PaymentMethod.cashOnDelivery.id &&
      current == 'due') {
    return 'paid';
  }
  return current;
}

/// One line describing how an order was paid, for readers and staff.
String paymentSummary(Map<String, dynamic> order) {
  final method = order['payment'];
  if (method == 'simulated') return 'Simulated payment';
  final cash = method == PaymentMethod.cashOnDelivery.id;
  final status = switch (order['paymentStatus']) {
    'due' => 'Due on delivery',
    'paid' => cash ? 'Paid on delivery' : 'Paid (demo)',
    'refunded' => 'Refunded (demo)',
    _ => null,
  };
  final ref = order['paymentRef'];
  return [
    PaymentMethod.from(method).label,
    ?status,
    if (ref is String) ref,
  ].join(' · ');
}

const _orderCooldown = Duration(minutes: 1);

Future<Map<String, dynamic>> hostedCommerceCall(
  Store store,
  String name,
  Map<String, dynamic> data,
) async {
  final uid = store.auth.currentUser?.uid;
  if (uid == null) throw const FormatException('Sign in to continue.');
  final commerce = _HostedCommerce(store.db, uid);
  return switch (name) {
    'checkoutPrint' => commerce.checkout(data),
    'checkoutPreloved' => commerce.checkoutPreloved(data),
    'setOrderStatus' => commerce.changeStatus(
      data['orderId'],
      data['status'],
      audited: true,
    ),
    'cancelPrintOrder' => commerce.changeStatus(data['orderId'], 'cancelled'),
    'purchaseDemoEbook' => commerce.purchase(
      data['bookId'],
      data['requestId'],
      data['expectedPrice'],
      PaymentMethod.from(data['paymentMethod'] ?? 'bkash'),
    ),
    'readEbook' => commerce.read(data['bookId']),
    _ => throw UnsupportedError(name),
  };
}

class _HostedCommerce {
  const _HostedCommerce(this.db, this.uid);
  final FirebaseFirestore db;
  final String uid;

  DocumentReference<_Data> book(String id) => db.collection('books').doc(id);
  DocumentReference<_Data> order(String id) => db.collection('orders').doc(id);
  DocumentReference<_Data> userItem(String collection, String id) =>
      db.collection('users').doc(uid).collection(collection).doc(id);

  Future<_Data> checkout(_Data request) async {
    final items = List<_Data>.from(request['items'] as List);
    if (items.isEmpty || items.length > hostedCheckoutLimit) {
      throw const FormatException(
        'Choose one to three different titles per order.',
      );
    }
    final address = {
      for (final field in ['name', 'phone', 'address']) field: request[field],
    };
    final method = PaymentMethod.from(request['paymentMethod']);
    final ref = order(request['requestId']);
    final throttle = db.collection('orderThrottle').doc(uid);
    return db.runTransaction((tx) async {
      final previous = (await tx.get(ref)).data();
      if (previous != null) {
        final previousItems = List<_Data>.from(previous['items'] as List);
        if (previous['kind'] != 'print' ||
            previous['uid'] != uid ||
            previous['payment'] != method.id ||
            !mapEquals(Map.from(previous['deliveryAddress'] as Map), address) ||
            previousItems.length != items.length ||
            !items.asMap().entries.every(
              (e) => [
                'bookId',
                'quantity',
                'unitPrice',
              ].every((key) => e.value[key] == previousItems[e.key][key]),
            )) {
          throw const FormatException(
            'That order reference is already in use.',
          );
        }
        return {'orderId': ref.id};
      }
      final last = (await tx.get(throttle)).data()?['updatedAt'];
      if (last is Timestamp &&
          DateTime.now().difference(last.toDate()) < _orderCooldown) {
        throw const FormatException(
          'You just placed an order. Please wait a minute before placing another.',
        );
      }
      final code = (request['coupon'] as String?)?.trim().toUpperCase();
      final couponRef = code == null || code.isEmpty
          ? null
          : db.collection('coupons').doc(code);
      final coupon = couponRef == null
          ? null
          : (await tx.get(couponRef)).data();
      final couponMark = couponRef == null
          ? null
          : userItem('coupons', couponRef.id);
      if (couponRef != null) {
        final now = DateTime.now();
        final starts = (coupon?['startsAt'] as Timestamp?)?.toDate();
        final ends = (coupon?['endsAt'] as Timestamp?)?.toDate();
        if (coupon == null ||
            coupon['active'] != true ||
            starts == null ||
            starts.isAfter(now) ||
            ends == null ||
            !ends.isAfter(now) ||
            (coupon['used'] as num) >= (coupon['limit'] as num) ||
            (coupon['audience'] == 'reader' && coupon['uid'] != uid) ||
            (coupon['audience'] == 'first' && last != null) ||
            (await tx.get(couponMark!)).exists) {
          throw FormatException(
            'The code ${couponRef.id} can no longer be used.',
          );
        }
      }
      final lines = <_Data>[];
      final stock = <int>[];
      var subtotal = 0;
      for (final item in items) {
        final id = item['bookId'] as String;
        final quantity = item['quantity'] as int;
        final current = (await tx.get(book(id))).data();
        final cart = (await tx.get(userItem('cart', id))).data();
        if (cart?['quantity'] != quantity) {
          throw const FormatException(
            'Your cart changed. Open the cart and review it again.',
          );
        }
        if (current == null ||
            current['status'] != 'published' ||
            current['printPrice'] is! int) {
          throw const FormatException(
            'An edition or its price changed. Review your cart again.',
          );
        }
        final listed = Book.fromMap(id, current);
        final wished =
            listed.onSale &&
            listed.wishlistOnly &&
            (await tx.get(userItem('wishlist', id))).exists;
        final price = listed.priceFor(wished: wished)!;
        if (price != item['unitPrice']) {
          throw const FormatException(
            'A price changed. Review your cart again.',
          );
        }
        final available = current['printStock'];
        if (available is! int ||
            quantity < 1 ||
            quantity > 20 ||
            available < quantity) {
          throw FormatException('Insufficient stock for ${current['title']}.');
        }
        stock.add(available - quantity);
        lines.add({
          'bookId': id,
          'title': current['title'],
          'unitPrice': price,
          'quantity': quantity,
        });
        subtotal += price * quantity;
      }
      for (var i = 0; i < lines.length; i++) {
        final id = lines[i]['bookId'] as String;
        tx.update(book(id), {
          'printStock': stock[i],
          'stockOrder': ref.id,
          'stockIndex': i,
        });
        tx.delete(userItem('cart', id));
      }
      var discount = 0;
      var delivery = hostedDeliveryPoisha;
      if (coupon != null) {
        final minOrder = (coupon['minOrder'] as num?)?.toInt() ?? 0;
        if (subtotal < minOrder) {
          throw FormatException(
            'Add ${money(minOrder - subtotal)} more to use ${couponRef!.id}.',
          );
        }
        final value = (coupon['value'] as num?)?.toInt() ?? 0;
        discount = switch (coupon['kind']) {
          'percent' => (subtotal * value) ~/ 100,
          'amount' => min(value, subtotal),
          _ => 0,
        };
        if (coupon['kind'] == 'delivery') delivery = 0;
        tx.update(couponRef!, {
          'used': (coupon['used'] as num).toInt() + 1,
          'lastOrder': ref.id,
        });
        tx.set(couponMark!, {
          'orderId': ref.id,
          'usedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.set(throttle, {
        'orderId': ref.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(ref, {
        'uid': uid,
        'kind': 'print',
        'payment': method.id,
        'paymentStatus': method.online ? 'paid' : 'due',
        if (method.online) 'paymentRef': demoPaymentRef(),
        'items': lines,
        'subtotal': subtotal,
        if (coupon != null) 'coupon': couponRef!.id,
        if (coupon != null) 'discount': discount,
        if (coupon?['kind'] == 'gift') 'gift': coupon!['gift'],
        'delivery': delivery,
        'total': subtotal - discount + delivery,
        'deliveryAddress': address,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return {'orderId': ref.id};
    });
  }

  /// Buys one checked pre-loved copy. The copy is marked sold in the same
  /// transaction so two readers cannot buy it.
  Future<_Data> checkoutPreloved(_Data request) {
    final address = {
      for (final field in ['name', 'phone', 'address']) field: request[field],
    };
    final method = PaymentMethod.from(request['paymentMethod']);
    final ref = order(request['requestId']);
    final copyRef = db.collection('preloved').doc(request['copyId'] as String);
    return db.runTransaction((tx) async {
      final copy = (await tx.get(copyRef)).data();
      if (copy == null ||
          copy['status'] != 'available' ||
          copy['price'] != request['unitPrice']) {
        throw const FormatException(
          'Someone else just bought this copy. Pick another edition.',
        );
      }
      final price = (copy['price'] as num).toInt();
      tx.update(copyRef, {'status': 'sold', 'orderId': ref.id, 'soldTo': uid});
      tx.set(ref, {
        'uid': uid,
        'kind': 'preloved',
        'payment': method.id,
        'paymentStatus': method.online ? 'paid' : 'due',
        if (method.online) 'paymentRef': demoPaymentRef(),
        'items': [
          {
            'copyId': copyRef.id,
            'bookId': copy['bookId'],
            'title': copy['title'],
            'unitPrice': price,
            'quantity': 1,
          },
        ],
        'subtotal': price,
        'delivery': hostedDeliveryPoisha,
        'total': price + hostedDeliveryPoisha,
        'deliveryAddress': address,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return {'orderId': ref.id};
    });
  }

  Future<_Data> changeStatus(String id, String next, {bool audited = false}) =>
      db.runTransaction((tx) async {
        final ref = order(id);
        final current = (await tx.get(ref)).data();
        if (current == null ||
            !(current['kind'] == 'print' || current['kind'] == 'preloved')) {
          throw const FormatException('This print order could not be found.');
        }
        if (current['status'] == next) return {'orderId': id, 'status': next};
        if (audited) {
          // The rules require this entry for every staff status change.
          tx.set(db.collection('audit').doc('order-$id-$next'), {
            'actorUid': uid,
            'action': 'order-status',
            'target': id,
            'from': current['status'],
            'to': next,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
        if (next == 'cancelled' && current['kind'] == 'print') {
          final lines = List<_Data>.from(current['items'] as List);
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            tx.update(book(line['bookId']), {
              'printStock': FieldValue.increment(line['quantity'] as int),
              'stockOrder': id,
              'stockIndex': i,
            });
          }
        }
        final payment = paymentAfter(current, next);
        tx.update(ref, {
          'status': next,
          'updatedAt': FieldValue.serverTimestamp(),
          if (payment != current['paymentStatus']) 'paymentStatus': payment,
        });
        return {'orderId': id, 'status': next};
      });

  Future<_Data> purchase(
    String id,
    String requestId,
    int expectedPrice,
    PaymentMethod method,
  ) => db.runTransaction((tx) async {
    final entitlement = userItem('library', id);
    final owned = (await tx.get(entitlement)).data();
    if (owned != null) return {'orderId': owned['orderId']};
    final current = (await tx.get(book(id))).data();
    if (current == null ||
        current['status'] != 'published' ||
        current['digitalVersion'] is! String ||
        current['ebookPrice'] != expectedPrice) {
      throw const FormatException(
        'This digital edition changed or is unavailable. Reopen the book to check.',
      );
    }
    final version = current['digitalVersion'] as String;
    final line = {
      'bookId': id,
      'quantity': 1,
      'unitPrice': expectedPrice,
      'title': current['title'],
      'version': version,
    };
    tx.set(order(requestId), {
      'uid': uid,
      'kind': 'ebook',
      'payment': method.id,
      'paymentStatus': 'paid',
      'paymentRef': demoPaymentRef(),
      'items': [line],
      'subtotal': expectedPrice,
      'delivery': 0,
      'total': expectedPrice,
      'status': 'delivered',
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    tx.set(entitlement, {
      'orderId': requestId,
      'bookId': id,
      'version': version,
      'title': current['title'],
      'author': current['author'],
      'language': current['language'] ?? 'English',
      'description': current['description'] ?? '',
      'genres': current['genres'] ?? [],
      'coverPath': current['coverPath'] ?? '',
      'purchasedAt': FieldValue.serverTimestamp(),
    });
    return {'orderId': requestId};
  });

  Future<_Data> read(String id) async {
    const server = GetOptions(source: Source.server);
    final owned = (await userItem('library', id).get(server)).data();
    if (owned == null) {
      throw const FormatException('Purchase this edition first.');
    }
    final version = owned['version'] as String;
    final file =
        (await db
                .collection('bookFiles')
                .doc(id)
                .collection('versions')
                .doc(version)
                .get(server))
            .data();
    if (file == null) {
      throw const FormatException('This edition is temporarily unavailable.');
    }
    return {
      'version': version,
      'text': file['text'],
      'assistantAllowed': file['assistantAllowed'] == true,
    };
  }
}
