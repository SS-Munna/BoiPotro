import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'brand.dart';
import 'discovery.dart';
import 'hosted_commerce.dart';
import 'shop.dart';
import 'store.dart';
import 'validators.dart';

const _deliveryFee = hostedDeliveryPoisha;
const _maxQuantity = 20;
const _maxCartLines = 20;

typedef _Document = QueryDocumentSnapshot<Map<String, dynamic>>;

class _Commerce {
  const _Commerce(this.store, this.uid);

  final Store store;
  final String uid;

  DocumentReference<Map<String, dynamic>> get user =>
      store.db.collection('users').doc(uid);
  CollectionReference<Map<String, dynamic>> get cart => user.collection('cart');
  CollectionReference<Map<String, dynamic>> get library =>
      user.collection('library');
  CollectionReference<Map<String, dynamic>> get bookmarks =>
      user.collection('bookmarks');
  DocumentReference<Map<String, dynamic>> progress(String id) =>
      user.collection('progress').doc(id);
  DocumentReference<Map<String, dynamic>> get settings =>
      readingSettings(store, uid);
  Query<Map<String, dynamic>> get orders => store.db
      .collection('orders')
      .where('uid', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(50);

  Future<void> add(Book book) => store.db.runTransaction((transaction) async {
    final ref = cart.doc(book.id);
    final snapshot = await transaction.get(ref);
    final quantity = (snapshot.data()?['quantity'] as num?)?.toInt() ?? 0;
    if (quantity >= min(book.stock, _maxQuantity)) {
      throw StateError('The available quantity is already in your cart.');
    }
    transaction.set(ref, {
      'quantity': quantity + 1,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  });

  Future<void> setQuantity(String bookId, int quantity) => quantity == 0
      ? cart.doc(bookId).delete()
      : cart.doc(bookId).set({
          'quantity': quantity,
          'updatedAt': FieldValue.serverTimestamp(),
        });
}

String _requestId() {
  final random = Random.secure();
  return List.generate(
    18,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

String _error(Object error) =>
    error is StateError ? error.message.toString() : displayError(error);

Future<void> addToPrintCart(
  BuildContext context,
  Store store,
  Book book,
  Future<bool> Function() requireSignIn,
) async {
  if (!await requireSignIn() || !context.mounted) return;
  final user = store.auth.currentUser;
  if (user == null) return;
  try {
    await _Commerce(store, user.uid).add(book);
    if (context.mounted) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              PrintCartScreen(store: store, requireSignIn: requireSignIn),
        ),
      );
    }
  } catch (error) {
    if (context.mounted) _snack(context, _error(error));
  }
}

Future<void> showEbookCheckout(
  BuildContext context,
  Store store,
  Book book,
  Future<bool> Function() requireSignIn,
) async {
  if (!await requireSignIn() || !context.mounted) return;
  final user = store.auth.currentUser;
  if (user == null) return;
  final commerce = _Commerce(store, user.uid);
  try {
    final owned = await commerce.library
        .doc(book.id)
        .get(const GetOptions(source: Source.server));
    if (!context.mounted) return;
    if (owned.exists) {
      await _openReader(
        context,
        commerce,
        _PurchasedBook(owned.id, owned.data()!, book: book),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _EbookCheckout(
          commerce: commerce,
          book: book,
          requireSignIn: requireSignIn,
        ),
      ),
    );
  } catch (error) {
    if (context.mounted) _snack(context, _error(error));
  }
}

class _AccountGate extends StatelessWidget {
  const _AccountGate({
    required this.store,
    required this.requireSignIn,
    required this.icon,
    required this.emptyTitle,
    required this.description,
    required this.builder,
  });

  final Store store;
  final Future<bool> Function() requireSignIn;
  final IconData icon;
  final String emptyTitle;
  final String description;
  final Widget Function(_Commerce) builder;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: store.auth.authStateChanges(),
    initialData: store.auth.currentUser,
    builder: (context, snapshot) {
      final user = snapshot.data;
      return user == null
          ? _Empty(
              icon: icon,
              title: emptyTitle,
              description: description,
              action: 'Log in',
              onAction: () => unawaited(requireSignIn()),
            )
          : KeyedSubtree(
              key: ValueKey(user.uid),
              child: builder(_Commerce(store, user.uid)),
            );
    },
  );
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    required this.description,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(24, 42, 24, 24),
    children: [
      Icon(icon, color: green, size: 36),
      const SizedBox(height: 10),
      Text(
        title,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 7),
      Text(
        description,
        textAlign: TextAlign.center,
        style: const TextStyle(color: muted),
      ),
      if (action != null && onAction != null) ...[
        const SizedBox(height: 18),
        Center(
          child: FilledButton(onPressed: onAction, child: Text(action!)),
        ),
      ],
    ],
  );
}

class _BillRow extends StatelessWidget {
  const _BillRow(
    this.label,
    this.amount, {
    this.total = false,
    this.saving = false,
  });

  final String label;
  final int amount;
  final bool total, saving;

  @override
  Widget build(BuildContext context) {
    final color = saving ? green : ink;
    final text = amount < 0 ? '−${money(-amount)}' : money(amount);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: BrandType.body(
                size: total ? 16 : 14,
                weight: total ? FontWeight.w700 : FontWeight.w400,
                color: saving ? green : ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, .4),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Text(
              amount == 0 && label == 'Delivery' ? 'Free' : text,
              key: ValueKey(amount),
              style:
                  (total
                          ? BrandType.display(size: 18)
                          : BrandType.body(size: 14, weight: FontWeight.w600))
                      .copyWith(
                        color: color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.title, this.description);

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: paleGreen,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Text.rich(
      TextSpan(
        style: const TextStyle(color: deepGreen),
        children: [
          TextSpan(
            text: '$title\n',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          TextSpan(text: description),
        ],
      ),
    ),
  );
}

class _CartLine {
  const _CartLine(this.document, this.book, {this.wished = false});
  final _Document document;
  final Book? book;
  final bool wished;

  /// What this reader pays per copy now, after any live discount.
  int get unitPrice => book?.priceFor(wished: wished) ?? 0;

  String get id => document.id;
  int get quantity => (document.data()['quantity'] as num?)?.toInt() ?? 0;
  bool get available =>
      book != null &&
      book!.printPrice != null &&
      quantity > 0 &&
      quantity <= min(_maxQuantity, book!.stock);
  int get extendedPrice => unitPrice * quantity;
  int get listPrice => (book?.printPrice ?? 0) * quantity;
  Map<String, dynamic> get payload => {'bookId': id, 'quantity': quantity};
}

class PrintCartScreen extends StatelessWidget {
  const PrintCartScreen({
    super.key,
    required this.store,
    required this.requireSignIn,
  });
  final Store store;
  final Future<bool> Function() requireSignIn;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Print Cart')),
    body: _AccountGate(
      store: store,
      requireSignIn: requireSignIn,
      icon: Icons.shopping_cart_outlined,
      emptyTitle: 'Log in to open your cart',
      description: 'Your cart stays with your Boi Potro account.',
      builder: (commerce) =>
          _CartBody(commerce: commerce, requireSignIn: requireSignIn),
    ),
  );
}

class _CartBody extends StatefulWidget {
  const _CartBody({required this.commerce, required this.requireSignIn});
  final _Commerce commerce;
  final Future<bool> Function() requireSignIn;

  @override
  State<_CartBody> createState() => _CartBodyState();
}

class _CartBodyState extends State<_CartBody> {
  late final _cart = widget.commerce.cart.snapshots();
  late final _books = widget.commerce.store.books();
  late final _wished = Shop(widget.commerce.store).wishlistIds();
  final _saving = <String>{};
  Set<String>? _selectedTitles;

  Future<void> _quantity(String id, int quantity) async {
    setState(() => _saving.add(id));
    try {
      await widget.commerce.setQuantity(id, quantity);
    } catch (error) {
      if (mounted) _snack(context, _error(error));
    } finally {
      if (mounted) setState(() => _saving.remove(id));
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _cart,
    builder: (context, cart) {
      if (cart.hasError) return _DataError(cart.error!);
      if (!cart.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      if (cart.data!.docs.isEmpty) {
        return const _Empty(
          icon: Icons.shopping_cart_outlined,
          title: 'Your cart is empty',
          description:
              'Choose a print edition from the catalogue to add it here.',
        );
      }
      return StreamBuilder<Set<String>>(
        stream: _wished,
        initialData: const {},
        builder: (context, wished) => StreamBuilder<List<Book>>(
          stream: _books,
          builder: (context, books) {
            if (books.hasError) return _DataError(books.error!);
            if (!books.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final byId = {for (final book in books.data!) book.id: book};
            final items = cart.data!.docs
                .map(
                  (doc) => _CartLine(
                    doc,
                    byId[doc.id],
                    wished: wished.data?.contains(doc.id) ?? false,
                  ),
                )
                .toList();
            final limit = widget.commerce.store.onlineDemo
                ? hostedCheckoutLimit
                : _maxCartLines;
            final chooseTitles = items.length > limit;
            final selectedIds =
                _selectedTitles ??
                items.take(limit).map((item) => item.id).toSet();
            final selected = chooseTitles
                ? items.where((item) => selectedIds.contains(item.id)).toList()
                : items;
            final subtotal = selected.fold(
              0,
              (total, item) => total + item.extendedPrice,
            );
            final listTotal = selected.fold(
              0,
              (total, item) => total + item.listPrice,
            );
            final ready =
                selected.isNotEmpty &&
                selected.length <= limit &&
                selected.every((item) => item.available);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                if (chooseTitles)
                  Text(
                    'Select up to $limit titles for this delivery. Other books stay in your cart.',
                  ),
                for (final item in items) ...[
                  if (chooseTitles)
                    CheckboxListTile(
                      title: Text(item.book?.title ?? 'Unavailable title'),
                      subtitle: const Text('Include in this delivery'),
                      value: selectedIds.contains(item.id),
                      onChanged: (value) => setState(() {
                        _selectedTitles = {...selectedIds};
                        if (value == true) {
                          _selectedTitles!.add(item.id);
                        } else {
                          _selectedTitles!.remove(item.id);
                        }
                      }),
                    ),
                  _cartTile(context, item),
                ],
                const SizedBox(height: 12),
                _BillRow('Subtotal', listTotal),
                if (listTotal > subtotal)
                  _BillRow('Discounts', subtotal - listTotal, saving: true),
                const _BillRow('Delivery', _deliveryFee),
                const Divider(),
                _BillRow(
                  'Estimated total',
                  subtotal + _deliveryFee,
                  total: true,
                ),
                if (listTotal > subtotal)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'You save ${money(listTotal - subtotal)} · codes go on the next step',
                      style: BrandType.body(
                        size: 13,
                        color: green,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (!ready)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Choose 1–$limit available titles and check the quantities before continuing.',
                      style: const TextStyle(color: muted),
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: !ready || _saving.isNotEmpty
                      ? null
                      : () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => _PrintCheckout(
                              commerce: widget.commerce,
                              items: selected,
                              subtotal: subtotal,
                              requireSignIn: widget.requireSignIn,
                            ),
                          ),
                        ),
                  child: const Text('Continue to delivery'),
                ),
              ],
            );
          },
        ),
      );
    },
  );

  Widget _cartTile(BuildContext context, _CartLine item) {
    final book = item.book;
    final saving = _saving.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (book != null) ...[
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    BookCover(store: widget.commerce.store, book: book),
                    if (book.onSale && (!book.wishlistOnly || item.wished))
                      Positioned(
                        right: -12,
                        top: -10,
                        child: SaleSeal(
                          percent: book.salePercent,
                          kind: SaleKind.parse(book.saleKind),
                          word: book.saleWord.isEmpty ? null : book.saleWord,
                          size: 34,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book?.title ?? 'Unavailable title',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (book?.printPrice case final price?)
                      PriceTag(
                        price: '${money(item.unitPrice)} each',
                        was: item.unitPrice < price ? money(price) : null,
                        size: 15,
                      ),
                    if (!item.available)
                      Text(
                        book == null
                            ? 'Removed from the catalogue'
                            : '${book.stock} copies available',
                        style: const TextStyle(color: muted),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove ${book?.title ?? 'title'}',
                onPressed: saving ? null : () => _quantity(item.id, 0),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                tooltip: 'Decrease quantity',
                onPressed: !saving && item.quantity > 1
                    ? () => _quantity(item.id, item.quantity - 1)
                    : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Semantics(
                label: 'Quantity',
                value: item.quantity.toString(),
                child: Text('${item.quantity}'),
              ),
              IconButton(
                tooltip: 'Increase quantity',
                onPressed:
                    !saving &&
                        book != null &&
                        item.quantity < min(book.stock, _maxQuantity)
                    ? () => _quantity(item.id, item.quantity + 1)
                    : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

/// Buys one checked pre-loved copy (no cart; one copy per order).
Future<void> buyPrelovedCopy(
  BuildContext context,
  Store store,
  PrelovedCopy copy,
  Future<bool> Function() requireSignIn,
) async {
  if (!await requireSignIn() || !context.mounted) return;
  final user = store.auth.currentUser;
  if (user == null) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _PrintCheckout(
        commerce: _Commerce(store, user.uid),
        items: const [],
        subtotal: copy.price,
        copy: copy,
        requireSignIn: requireSignIn,
      ),
    ),
  );
}

class _PrintCheckout extends StatefulWidget {
  const _PrintCheckout({
    required this.commerce,
    required this.items,
    required this.subtotal,
    required this.requireSignIn,
    this.copy,
  });

  final _Commerce commerce;
  final List<_CartLine> items;
  final int subtotal;
  final PrelovedCopy? copy;
  final Future<bool> Function() requireSignIn;

  @override
  State<_PrintCheckout> createState() => _PrintCheckoutState();
}

class _PrintCheckoutState extends State<_PrintCheckout> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.commerce.store.auth.currentUser?.displayName ?? '',
  );
  final _phone = TextEditingController();
  final _address = TextEditingController();
  String? _requestKey;
  Map<String, String>? _sentDelivery;
  PaymentMethod _method = PaymentMethod.cashOnDelivery;
  bool _busy = false;
  String? _message;
  final _code = TextEditingController();
  Coupon? _coupon;
  String? _codeMessage;
  bool _checking = false;

  int get _discount => _coupon?.discountOn(widget.subtotal) ?? 0;
  int get _delivery => _coupon?.deliveryOn() ?? _deliveryFee;
  int get _total => widget.subtotal - _discount + _delivery;

  Future<void> _applyCode() async {
    final text = _code.text.trim().toUpperCase();
    if (text.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _checking = true;
      _codeMessage = null;
    });
    final shop = Shop(widget.commerce.store);
    try {
      final coupon = await shop.coupon(text);
      final problem = coupon == null
          ? 'We couldn’t find the code $text.'
          : await shop.couponProblem(coupon, widget.subtotal);
      if (!mounted) return;
      setState(() {
        _coupon = problem == null ? coupon : null;
        _codeMessage = problem ?? '${coupon!.code} applied · ${coupon.summary}';
      });
    } catch (error) {
      if (mounted) setState(() => _codeMessage = _error(error));
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _place() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (_method.online && !await confirmDemoPayment(context, _method, _total)) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final delivery = {
      'name': _name.text.trim(),
      'phone': Validate.bdMobile(_phone.text) ?? _phone.text.trim(),
      'address': _address.text.trim(),
      'paymentMethod': _method.id,
    };
    if (_sentDelivery == null ||
        !delivery.entries.every(
          (entry) => _sentDelivery![entry.key] == entry.value,
        )) {
      _requestKey = _requestId();
      _sentDelivery = delivery;
    }
    try {
      final copy = widget.copy;
      final response = copy != null
          ? await widget.commerce.store.call('checkoutPreloved', {
              'requestId': _requestKey,
              ...delivery,
              'copyId': copy.id,
              'unitPrice': copy.price,
            })
          : await widget.commerce.store.call('checkoutPrint', {
              'requestId': _requestKey,
              ...delivery,
              if (_coupon != null) 'coupon': _coupon!.code,
              'items': widget.items
                  .map(
                    (item) => {
                      ...item.payload,
                      if (widget.commerce.store.onlineDemo)
                        'unitPrice': item.unitPrice,
                    },
                  )
                  .toList(),
            });
      if (!mounted) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => OrdersScreen(
            store: widget.commerce.store,
            requireSignIn: widget.requireSignIn,
            confirmedOrder: response['orderId'] as String?,
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = _error(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Delivery')),
    body: Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text(
            'Deliver your books',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            'Review delivery details and confirm your order.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _name,
            enabled: !_busy,
            maxLength: 100,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(
              labelText: 'Recipient name',
              counterText: '',
            ),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (value) =>
                Validate.personName(value, label: 'Recipient name'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            enabled: !_busy,
            maxLength: 24,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            inputFormatters: phoneInput,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              hintText: '01XXXXXXXXX',
              counterText: '',
            ),
            validator: Validate.phone,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _address,
            enabled: !_busy,
            maxLength: 250,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            autofillHints: const [AutofillHints.fullStreetAddress],
            decoration: const InputDecoration(
              labelText: 'Delivery address',
              hintText: 'House, road, area and district',
            ),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: Validate.address,
          ),
          if (widget.copy != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Pre-loved · ${widget.copy!.title} · ${conditionLabel(widget.copy!.condition)}, checked by our staff',
                style: BrandType.body(size: 14, weight: FontWeight.w600),
              ),
            ),
          if (widget.copy == null) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    enabled: !_busy && !_checking,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _applyCode(),
                    decoration: InputDecoration(
                      labelText: 'Coupon code',
                      hintText: 'PROTHOM',
                      prefixIcon: const Icon(Icons.local_offer_outlined),
                      suffixIcon: _coupon == null
                          ? null
                          : IconButton(
                              tooltip: 'Remove code',
                              onPressed: () => setState(() {
                                _coupon = null;
                                _codeMessage = null;
                                _code.clear();
                              }),
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: 54,
                  child: OutlinedButton(
                    onPressed: _busy || _checking ? null : _applyCode,
                    child: Text(_checking ? '…' : 'Apply'),
                  ),
                ),
              ],
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _codeMessage == null
                  ? const SizedBox(height: 8)
                  : Padding(
                      key: ValueKey(_codeMessage),
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                      child: Text(
                        _codeMessage!,
                        style: BrandType.body(
                          size: 13,
                          weight: FontWeight.w600,
                          color: _coupon == null
                              ? Theme.of(context).colorScheme.error
                              : green,
                        ),
                      ),
                    ),
            ),
          ],
          const SizedBox(height: 6),
          _BillRow('Subtotal', widget.subtotal),
          if (_discount > 0)
            _BillRow('Code ${_coupon!.code}', -_discount, saving: true),
          _BillRow('Delivery', _delivery),
          if (_coupon?.kind == 'gift')
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '🎁 Free gift in the parcel: ${_coupon!.gift}',
                style: BrandType.body(size: 13, color: green),
              ),
            ),
          const Divider(),
          _BillRow('Total', _total, total: true),
          const SizedBox(height: 14),
          PaymentMethodPicker(
            methods: PaymentMethod.values,
            selected: _method,
            enabled: !_busy,
            onChanged: (method) => setState(() => _method = method),
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy ? null : _place,
            child: Text(
              _busy
                  ? 'Placing order…'
                  : _method.online
                  ? 'Pay ${money(_total)} with ${_method.label}'
                  : 'Place cash-on-delivery order',
            ),
          ),
        ],
      ),
    ),
  );
}

class _DataError extends StatelessWidget {
  const _DataError(this.error);
  final Object error;

  @override
  Widget build(BuildContext context) => _Empty(
    icon: Icons.cloud_off_outlined,
    title: 'Couldn’t load this view',
    description: _error(error),
  );
}

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({
    super.key,
    required this.store,
    required this.requireSignIn,
    this.confirmedOrder,
  });
  final Store store;
  final Future<bool> Function() requireSignIn;
  final String? confirmedOrder;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Orders')),
    body: _AccountGate(
      store: store,
      requireSignIn: requireSignIn,
      icon: Icons.receipt_long_outlined,
      emptyTitle: 'Log in to view your orders',
      description: 'Track your print deliveries and find your e-book receipts.',
      builder: (commerce) =>
          _OrdersBody(commerce: commerce, confirmedOrder: confirmedOrder),
    ),
  );
}

class _OrdersBody extends StatefulWidget {
  const _OrdersBody({required this.commerce, this.confirmedOrder});
  final _Commerce commerce;
  final String? confirmedOrder;

  @override
  State<_OrdersBody> createState() => _OrdersBodyState();
}

class _OrdersBodyState extends State<_OrdersBody> {
  late final _orders = widget.commerce.orders.snapshots();
  final _cancelling = <String>{};

  Future<void> _cancel(String id) async {
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: const Text('The reserved copies will return to stock.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep order'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel order'),
          ),
        ],
      ),
    );
    if (answer != true || !mounted) return;
    setState(() => _cancelling.add(id));
    try {
      await widget.commerce.store.call('cancelPrintOrder', {'orderId': id});
      if (mounted) _snack(context, 'Order cancelled.');
    } catch (error) {
      if (mounted) _snack(context, _error(error));
    } finally {
      if (mounted) setState(() => _cancelling.remove(id));
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _orders,
    builder: (context, snapshot) {
      if (snapshot.hasError) return _DataError(snapshot.error!);
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final orders = snapshot.data!.docs;
      if (orders.isEmpty) {
        return const _Empty(
          icon: Icons.receipt_long_outlined,
          title: 'No orders yet',
          description:
              'Your print orders and e-book purchases will appear here.',
        );
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        children: [
          if (widget.confirmedOrder != null) ...[
            _Notice(
              'Order placed',
              'Your order reference is ${widget.confirmedOrder}. Track its delivery below.',
            ),
            const SizedBox(height: 12),
          ],
          for (final order in orders) _orderCard(context, order),
        ],
      );
    },
  );

  Widget _orderCard(BuildContext context, _Document order) {
    final data = order.data();
    final digital = data['kind'] == 'ebook';
    final delivery = data['deliveryAddress'] as Map?;
    final created = (data['createdAt'] as Timestamp?)?.toDate();
    final items = (data['items'] as List? ?? const [])
        .whereType<Map>()
        .toList();
    final state = data['status'] as String? ?? 'pending';
    final status = '${state[0].toUpperCase()}${state.substring(1)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(13),
      ),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        initiallyExpanded: widget.confirmedOrder == order.id,
        leading: Icon(
          digital ? Icons.menu_book_outlined : Icons.local_shipping_outlined,
          color: green,
        ),
        title: Text(
          digital
              ? 'E-book purchase'
              : data['kind'] == 'preloved'
              ? 'Pre-loved order'
              : 'Print order',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          [
            status,
            if (created != null)
              MaterialLocalizations.of(context).formatMediumDate(created),
          ].join(' · '),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 10),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          SelectableText(
            'Order ${order.id}',
            style: const TextStyle(color: muted),
          ),
          if (!digital) ...[
            const SizedBox(height: 10),
            _OrderStamps(status: state),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 7),
          for (final item in items)
            _BillRow(
              '${item['title']} × ${item['quantity']}',
              ((item['quantity'] as num?)?.toInt() ?? 0) *
                  ((item['unitPrice'] as num?)?.toInt() ?? 0),
            ),
          if ((data['discount'] as num? ?? 0) > 0)
            _BillRow(
              'Code ${data['coupon']}',
              -(data['discount'] as num).toInt(),
              saving: true,
            ),
          if (data['gift'] case final String gift)
            Text('🎁 Free gift: $gift', style: const TextStyle(color: green)),
          if (!digital)
            _BillRow('Delivery', (data['delivery'] as num?)?.toInt() ?? 0),
          _BillRow('Total', (data['total'] as num?)?.toInt() ?? 0, total: true),
          if (data['payment'] != null)
            Text(paymentSummary(data), style: const TextStyle(color: muted)),
          if (!digital && delivery != null)
            Text(
              [
                delivery['name'],
                delivery['phone'],
                delivery['address'],
              ].whereType<String>().join('\n'),
              style: const TextStyle(color: muted),
            ),
          if (data['kind'] == 'print' && state == 'pending')
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _cancelling.contains(order.id)
                    ? null
                    : () => _cancel(order.id),
                child: const Text('Cancel order'),
              ),
            ),
        ],
      ),
    );
  }
}

class _EbookCheckout extends StatefulWidget {
  const _EbookCheckout({
    required this.commerce,
    required this.book,
    required this.requireSignIn,
  });
  final _Commerce commerce;
  final Book book;
  final Future<bool> Function() requireSignIn;

  @override
  State<_EbookCheckout> createState() => _EbookCheckoutState();
}

class _EbookCheckoutState extends State<_EbookCheckout> {
  late final _request = _requestId();
  PaymentMethod _method = PaymentMethod.bkash;
  bool _busy = false;
  String? _message;

  Future<void> _pay() async {
    if (_busy) return;
    final price = widget.book.ebookPrice;
    if (price == null || !await confirmDemoPayment(context, _method, price)) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.commerce.store.call('purchaseDemoEbook', {
        'bookId': widget.book.id,
        'requestId': _request,
        'paymentMethod': _method.id,
        if (widget.commerce.store.onlineDemo)
          'expectedPrice': widget.book.ebookPrice,
      });
      if (!mounted) return;
      Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('My Library')),
            body: LibraryScreen(
              store: widget.commerce.store,
              requireSignIn: widget.requireSignIn,
              addedBookTitle: widget.book.title,
            ),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = _error(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final demo = widget.commerce.store.demo || widget.commerce.store.onlineDemo;
    final price = widget.book.ebookPrice;
    final theme = Theme.of(context).textTheme;
    final book = widget.book;
    return Scaffold(
      appBar: AppBar(title: const Text('E-book checkout')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        children: [
          Text(
            'Buy this e-book',
            style: theme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          const Text(
            'Your purchase will be added to My Library.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: field,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                BookCover(
                  store: widget.commerce.store,
                  book: book,
                  width: 70,
                  height: 106,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        style: theme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(book.author),
                      Text(
                        'E-book · ${book.language}',
                        style: const TextStyle(color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (price != null) ...[
            _BillRow('E-book', price),
            const Divider(),
            _BillRow('Total', price, total: true),
          ],
          const SizedBox(height: 10),
          if (demo) ...[
            PaymentMethodPicker(
              methods: const [PaymentMethod.bkash, PaymentMethod.sslcommerz],
              selected: _method,
              enabled: !_busy,
              onChanged: (method) => setState(() => _method = method),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: price == null || _busy ? null : _pay,
              child: Text(
                _busy
                    ? 'Confirming purchase…'
                    : 'Pay ${money(price ?? 0)} with ${_method.label}',
              ),
            ),
          ] else
            const _Notice(
              'Digital checkout unavailable',
              'The store is preparing secure Google Play checkout.',
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _PurchasedBook {
  const _PurchasedBook(this.id, this.data, {this.book});

  final String id;
  final Map<String, dynamic> data;
  final Book? book;

  String get version => data['version']?.toString() ?? '';
  Book get display => book ?? Book.fromMap(id, {...data, 'status': 'archived'});
}

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({
    super.key,
    required this.store,
    required this.requireSignIn,
    this.browse,
    this.addedBookTitle,
  });
  final Store store;
  final Future<bool> Function() requireSignIn;
  final VoidCallback? browse;
  final String? addedBookTitle;

  @override
  Widget build(BuildContext context) {
    return _AccountGate(
      store: store,
      requireSignIn: requireSignIn,
      icon: Icons.library_books_outlined,
      emptyTitle: 'Your e-books live here',
      description: 'Log in to open My Library and resume reading.',
      builder: (commerce) => _LibraryBody(
        commerce: commerce,
        browse: browse,
        addedBookTitle: addedBookTitle,
      ),
    );
  }
}

class _LibraryBody extends StatefulWidget {
  const _LibraryBody({
    required this.commerce,
    this.browse,
    this.addedBookTitle,
  });
  final _Commerce commerce;
  final VoidCallback? browse;
  final String? addedBookTitle;

  @override
  State<_LibraryBody> createState() => _LibraryBodyState();
}

class _LibraryBodyState extends State<_LibraryBody> {
  late final _library = widget.commerce.library
      .orderBy('purchasedAt', descending: true)
      .snapshots();
  late final _progress = widget.commerce.user
      .collection('progress')
      .snapshots();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _library,
        builder: (context, snapshot) {
          if (snapshot.hasError) return _DataError(snapshot.error!);
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final books = snapshot.data!.docs;
          if (books.isEmpty) {
            return _Empty(
              icon: Icons.library_books_outlined,
              title: 'Find your first e-book',
              description:
                  'Buy an e-book in the catalogue to start reading here.',
              action: 'Browse books',
              onAction: widget.browse,
            );
          }
          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _progress,
            builder: (context, progress) {
              final started = {
                for (final doc in progress.data?.docs ?? const <_Document>[])
                  doc.id,
              };
              final purchases = [
                for (final document in books)
                  _PurchasedBook(document.id, document.data()),
              ];
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 26),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          'My library',
                          style: BrandType.display(
                            size: 28,
                            weight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${books.length} e-book${books.length == 1 ? '' : 's'}',
                        style: BrandType.body(size: 13, color: muted),
                      ),
                    ],
                  ),
                  if (widget.addedBookTitle case final title?) ...[
                    const SizedBox(height: 14),
                    _Notice('Added to My Library', '$title is ready to read.'),
                  ],
                  const SizedBox(height: 18),
                  _Shelf(
                    commerce: widget.commerce,
                    books: purchases,
                    started: started,
                  ),
                  const SizedBox(height: 10),
                  for (final purchased in purchases)
                    _libraryCard(
                      context,
                      purchased,
                      started.contains(purchased.id),
                    ),
                ],
              );
            },
          );
        },
      );

  Widget _libraryCard(
    BuildContext context,
    _PurchasedBook purchased,
    bool started,
  ) {
    final book = purchased.display;
    return InkWell(
      onTap: () => _openReader(context, widget.commerce, purchased),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book.title, style: BrandType.display(size: 17)),
                  Text(
                    started
                        ? '${book.author} · reading'
                        : '${book.author} · not started',
                    style: BrandType.body(size: 12, color: muted),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _openReader(context, widget.commerce, purchased),
              child: Text(started ? 'Continue reading' : 'Read online'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Purchased books standing on a shelf. A marigold ribbon marks books in progress.
class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.commerce,
    required this.books,
    required this.started,
  });

  final _Commerce commerce;
  final List<_PurchasedBook> books;
  final Set<String> started;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 168,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(left: 6, right: 6, top: 12),
          itemCount: books.length,
          separatorBuilder: (_, _) => const SizedBox(width: 16),
          itemBuilder: (context, index) {
            final purchased = books[index];
            return Semantics(
              button: true,
              label: 'Open ${purchased.display.title}',
              child: GestureDetector(
                onTap: () => _openReader(context, commerce, purchased),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomLeft,
                  children: [
                    BookCover(
                      store: commerce.store,
                      book: purchased.display,
                      width: 104,
                      height: 156,
                    ),
                    if (started.contains(purchased.id))
                      Positioned(
                        top: -10,
                        right: 14,
                        child: ClipPath(
                          clipper: _RibbonClip(),
                          child: Container(
                            width: 12,
                            height: 44,
                            color: marigold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      Container(height: 9, color: ink),
      Container(height: 5, color: line),
    ],
  );
}

class _RibbonClip extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(size.width / 2, size.height * .82)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_RibbonClip oldClipper) => false;
}

Future<void> _openReader(
  BuildContext context,
  _Commerce commerce,
  _PurchasedBook purchased,
) {
  ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _ReaderLoader(commerce: commerce, purchased: purchased),
    ),
  );
}

class _ReaderBook {
  const _ReaderBook({
    required this.chapters,
    required this.version,
    required this.allowAssistant,
    required this.savedAnchor,
    required this.settings,
  });

  final List<_Chapter> chapters;
  final String version;
  final bool allowAssistant;
  final int savedAnchor;
  final Map<String, dynamic> settings;
}

class _Chapter {
  const _Chapter(this.title, this.paragraphs, this.start);
  final String title;
  final List<String> paragraphs;
  final int start;

  bool contains(int anchor) =>
      anchor >= start && anchor < start + paragraphs.length;
}

// A short line counts as a heading only when it isn't dialogue or a finished
// sentence. Closing quotes and brackets after the punctuation are ignored.
final _openingQuote = RegExp('^["\'“‘«„(\\[]');
final _sentenceEnd = RegExp('[.!?।॥…,;:—–-]["\'”’»)\\]]*\$');

/// The chapter titles and paragraphs the reader shows for [text].
@visibleForTesting
List<({String title, List<String> paragraphs})> readerChapters(
  String text,
  String title,
) => [
  for (final chapter in _readChapters(text, title))
    (title: chapter.title, paragraphs: chapter.paragraphs),
];

List<_Chapter> _readChapters(String text, String title) {
  final blocks = text
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split(RegExp(r'\n[ \t]*\n+'))
      .map((block) => block.trim())
      .where((block) => block.isNotEmpty)
      .toList();
  if (blocks.isNotEmpty && searchText(blocks.first) == searchText(title)) {
    blocks.removeAt(0);
  }
  if (blocks.isNotEmpty &&
      blocks.first == 'Original demonstration story prepared for Boi Potro.') {
    blocks.removeAt(0);
  }
  final sections = <_Chapter>[];
  var chapterTitle = title;
  var paragraphs = <String>[];
  var start = 0;

  void nextSection() {
    if (paragraphs.isEmpty) return;
    sections.add(_Chapter(chapterTitle, paragraphs, start));
    start += paragraphs.length;
    paragraphs = <String>[];
  }

  for (var index = 0; index < blocks.length; index++) {
    final block = blocks[index];
    final titleLine =
        block.startsWith('#') ||
        (index + 1 < blocks.length &&
            !block.contains('\n') &&
            block.length <= 55 &&
            blocks[index + 1].length > block.length * 2 &&
            !_openingQuote.hasMatch(block) &&
            !_sentenceEnd.hasMatch(block));
    if (titleLine) {
      nextSection();
      chapterTitle = block.replaceFirst(RegExp(r'^#+\s*'), '');
    } else {
      if (paragraphs.length == 9) {
        nextSection();
        if (!chapterTitle.endsWith(' (continued)')) {
          chapterTitle = '$chapterTitle (continued)';
        }
      }
      paragraphs.add(block);
    }
  }
  nextSection();
  return sections;
}

class _ReaderLoader extends StatefulWidget {
  const _ReaderLoader({required this.commerce, required this.purchased});
  final _Commerce commerce;
  final _PurchasedBook purchased;

  @override
  State<_ReaderLoader> createState() => _ReaderLoaderState();
}

class _ReaderLoaderState extends State<_ReaderLoader> {
  late Future<_ReaderBook> _reader = _load();

  Future<Map<String, dynamic>> _optional(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    try {
      return (await ref.get()).data() ?? const {};
    } on FirebaseException {
      return const {};
    }
  }

  Future<_ReaderBook> _load() async {
    final result = await Future.wait([
      widget.commerce.store.call('readEbook', {'bookId': widget.purchased.id}),
      _optional(widget.commerce.progress(widget.purchased.id)),
      _optional(widget.commerce.settings),
    ]);
    final data = result[0];
    final version = data['version']?.toString() ?? widget.purchased.version;
    final chapters = _readChapters(
      data['text'] as String? ?? '',
      widget.purchased.display.title,
    );
    if (chapters.isEmpty) {
      throw const FormatException(
        'This edition does not contain any readable pages.',
      );
    }
    final saved = result[1];
    final legacyOrSameVersion =
        saved['version'] == null || saved['version'].toString() == version;
    final anchor = legacyOrSameVersion
        ? (saved['anchor'] as num?)?.toInt() ?? 0
        : 0;
    return _ReaderBook(
      chapters: chapters,
      version: version,
      allowAssistant: data['assistantAllowed'] == true,
      savedAnchor: anchor,
      settings: result[2],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_ReaderBook>(
    future: _reader,
    builder: (context, snapshot) {
      if (snapshot.data case final reader?) {
        return _Reader(
          commerce: widget.commerce,
          purchased: widget.purchased,
          reader: reader,
        );
      }
      return Scaffold(
        appBar: AppBar(title: Text(widget.purchased.display.title)),
        body: snapshot.hasError
            ? _Empty(
                icon: Icons.lock_outline,
                title: 'Couldn’t open this edition',
                description: _error(snapshot.error!),
                action: 'Try again',
                onAction: () => setState(() {
                  _reader = _load();
                }),
              )
            : const Center(child: CircularProgressIndicator()),
      );
    },
  );
}

enum _Paper {
  light(
    'Light',
    Color(0xfffbf8f1),
    Color(0xff1c1b18),
    Color(0xff5e5a50),
    Color(0xff1f3fbf),
  ),
  comfort(
    'Paper',
    Color(0xfff4efe4),
    Color(0xff1c1b18),
    Color(0xff5e5a50),
    Color(0xff1f3fbf),
  ),
  night(
    'Night',
    Color(0xff17150f),
    Color(0xffe8e1d2),
    Color(0xffb4ac9c),
    Color(0xffb8e04a),
  );

  const _Paper(
    this.label,
    this.background,
    this.foreground,
    this.secondary,
    this.accent,
  );
  final String label;
  final Color background;
  final Color foreground;
  final Color secondary;
  final Color accent;
}

class _Reader extends StatefulWidget {
  const _Reader({
    required this.commerce,
    required this.purchased,
    required this.reader,
  });

  final _Commerce commerce;
  final _PurchasedBook purchased;
  final _ReaderBook reader;

  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> with WidgetsBindingObserver {
  final _scroll = ScrollController();
  late final _marks = widget.commerce.bookmarks
      .where('bookId', isEqualTo: widget.purchased.id)
      .snapshots();
  late _Paper _paper;
  late double _font;
  late int _page;
  late int _anchor;
  late List<GlobalKey> _keys;
  int? _lastSavedAnchor;
  Timer? _debounce;
  bool _restoring = false;
  bool _savingMark = false;

  List<_Chapter> get _chapters => widget.reader.chapters;
  _Chapter get _chapter => _chapters[_page];
  bool get _mayShare =>
      widget.reader.allowAssistant && widget.commerce.store.aiApp != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final settings = widget.reader.settings;
    _font = ((settings['fontSize'] as num?)?.toDouble() ?? 19.0)
        .clamp(12, 40)
        .toDouble();
    _paper = _Paper.values.firstWhere(
      (paper) => paper.name == settings['theme'],
      orElse: () => _Paper.comfort,
    );
    _page = max(
      0,
      _chapters.indexWhere(
        (chapter) => chapter.contains(widget.reader.savedAnchor),
      ),
    );
    _anchor = _chapter.contains(widget.reader.savedAnchor)
        ? widget.reader.savedAnchor
        : _chapter.start;
    _setKeys();
    _scroll.addListener(_trackAnchor);
    _restorePosition();
    _scheduleSave();
  }

  void _setKeys() {
    _keys = List.generate(_chapter.paragraphs.length, (_) => GlobalKey());
  }

  void _trackAnchor() {
    if (_restoring || !_scroll.hasClients) return;
    var anchor = _chapter.start;
    final offset = _scroll.offset + 16;
    for (var i = 0; i < _keys.length; i++) {
      final render = _keys[i].currentContext?.findRenderObject();
      if (render == null || !render.attached) continue;
      if (RenderAbstractViewport.of(render)
              .getOffsetToReveal(render, 0)
              .offset <=
          offset) {
        anchor = _chapter.start + i;
      }
    }
    if (anchor == _anchor) return;
    setState(() => _anchor = anchor);
    _scheduleSave();
  }

  void _restorePosition() {
    _restoring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_scroll.hasClients) {
        _restoring = false;
        return;
      }
      final paragraph = _anchor - _chapter.start;
      final render = _keys[paragraph].currentContext?.findRenderObject();
      var target = 0.0;
      if (paragraph > 0 && render != null && render.attached) {
        target = RenderAbstractViewport.of(render)
            .getOffsetToReveal(render, 0)
            .offset;
      }
      _scroll.jumpTo(
        target.clamp(0, _scroll.position.maxScrollExtent).toDouble(),
      );
      _restoring = false;
    });
  }

  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _saveProgress);
  }

  void _saveProgress() {
    if (_lastSavedAnchor == _anchor ||
        widget.commerce.store.auth.currentUser?.uid != widget.commerce.uid) {
      return;
    }
    final anchor = _anchor;
    _lastSavedAnchor = anchor;
    unawaited(
      widget.commerce
          .progress(widget.purchased.id)
          .set({
            'anchor': anchor,
            'chapter': _page,
            'paragraph': anchor - _chapter.start,
            if (widget.reader.version.isNotEmpty)
              'version': widget.reader.version,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .catchError((Object error) {
            if (_lastSavedAnchor == anchor) _lastSavedAnchor = null;
            if (mounted) {
              _snack(context, 'Couldn’t save your reading position.');
            }
          }),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _saveProgress();
    }
  }

  void _go(int page, {int? anchor}) {
    setState(() {
      _page = page;
      _anchor = anchor ?? _chapter.start;
      _setKeys();
    });
    _restorePosition();
    _saveProgress();
  }

  Future<void> _toggleMark(_Document? existing) async {
    if (_savingMark) return;
    setState(() => _savingMark = true);
    try {
      if (existing != null) {
        await existing.reference.delete();
      } else {
        await widget.commerce.bookmarks
            .doc('${widget.purchased.id}_$_anchor')
            .set({
              'bookId': widget.purchased.id,
              'anchor': _anchor,
              'chapter': _page,
              'paragraph': _anchor - _chapter.start,
              'label': String.fromCharCodes(_chapter.title.runes.take(120)),
              if (widget.reader.version.isNotEmpty)
                'version': widget.reader.version,
              'createdAt': FieldValue.serverTimestamp(),
            });
      }
    } catch (error) {
      if (mounted) _snack(context, _error(error));
    } finally {
      if (mounted) setState(() => _savingMark = false);
    }
  }

  Future<void> _openBookmarks(List<_Document> marks) async {
    final ordered = marks.toList()
      ..sort(
        (a, b) =>
            (a.data()['anchor'] as int).compareTo(b.data()['anchor'] as int),
      );
    final place = await showModalBottomSheet<({int anchor, _Document? edit})>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(
            title: Text(
              'Bookmarks',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          if (ordered.isEmpty)
            const ListTile(
              subtitle: Text(
                'Tap the bookmark icon while reading to save a passage.',
              ),
            ),
          for (final mark in ordered)
            ListTile(
              leading: const Icon(Icons.bookmark_outline),
              title: Text(mark.data()['label'] as String? ?? 'Saved passage'),
              subtitle: Text(
                'Page ${(mark.data()['chapter'] as int? ?? 0) + 1}',
              ),
              onTap: () => Navigator.pop(context, (
                anchor: mark.data()['anchor'] as int,
                edit: null,
              )),
              trailing: IconButton(
                tooltip: 'Rename bookmark',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.pop(context, (
                  anchor: mark.data()['anchor'] as int,
                  edit: mark,
                )),
              ),
            ),
        ],
      ),
    );
    if (!mounted || place == null) return;
    if (place.edit case final editing?) {
      await _renameBookmark(editing);
      return;
    }
    final page = _chapters.indexWhere(
      (chapter) => chapter.contains(place.anchor),
    );
    if (page >= 0) _go(page, anchor: place.anchor);
  }

  Future<void> _renameBookmark(_Document mark) async {
    var name = mark.data()['label'] as String? ?? '';
    final label = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename bookmark'),
        content: TextFormField(
          initialValue: name,
          maxLength: 120,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Bookmark name'),
          onChanged: (value) => name = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || label == null || label.isEmpty) return;
    try {
      await mark.reference.update({'label': label});
    } catch (error) {
      if (mounted) _snack(context, _error(error));
    }
  }

  Future<void> _preferences() async {
    final preferences =
        await showModalBottomSheet<({double font, _Paper paper})>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          builder: (_) => _ReaderPreferences(font: _font, paper: _paper),
        );
    if (preferences == null || !mounted) return;
    setState(() {
      _font = preferences.font;
      _paper = preferences.paper;
    });
    _restorePosition();
    try {
      await widget.commerce.settings.set({
        'fontSize': _font,
        'theme': _paper.name,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (error) {
      if (mounted) _snack(context, _error(error));
    }
  }

  // The permission comes from the edition itself. The server returned it with
  // the text when this reader opened, for both the hosted and local stores.
  Future<bool> _checkExcerptPermission() async =>
      _mayShare &&
      widget.commerce.store.auth.currentUser?.uid == widget.commerce.uid;

  void _ask({String? excerpt}) => unawaited(
    showReadingAssistant(
      context,
      widget.commerce.store,
      widget.purchased.display,
      excerpt: excerpt,
      mayShareExcerpt: excerpt == null ? null : _checkExcerptPermission,
    ),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _saveProgress();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: _marks,
    builder: (context, snapshot) {
      final marks = (snapshot.data?.docs ?? const <_Document>[]).where((mark) {
        final version = mark.data()['version'];
        return version == null || version.toString() == widget.reader.version;
      }).toList();
      final currentMark = marks
          .where((mark) => mark.data()['anchor'] == _anchor)
          .firstOrNull;
      final accent = _paper.accent;
      final foreground = _paper.foreground;
      return Scaffold(
        backgroundColor: _paper.background,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: _paper.background,
          foregroundColor: foreground,
          // The app theme sets an ink title and dark status-bar icons; the
          // reader follows its own paper instead, so Night stays readable.
          titleTextStyle: BrandType.display(
            size: 20,
            weight: FontWeight.w700,
            color: foreground,
          ),
          systemOverlayStyle: _paper == _Paper.night
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          title: Text(
            widget.purchased.display.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: currentMark == null ? 'Add bookmark' : 'Remove bookmark',
              onPressed: _savingMark ? null : () => _toggleMark(currentMark),
              icon: Icon(
                currentMark == null ? Icons.bookmark_border : Icons.bookmark,
                color: accent,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Reader tools',
              onSelected: (tool) {
                switch (tool) {
                  case 'type':
                    _preferences();
                  case 'marks':
                    _openBookmarks(marks);
                  case 'assistant':
                    _ask();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'type', child: Text('Font and theme')),
                PopupMenuItem(value: 'marks', child: Text('Bookmarks')),
                PopupMenuItem(
                  value: 'assistant',
                  child: Text('Reading assistant'),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(23, 22, 23, 30),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _chapter.title,
                          style: TextStyle(
                            fontFamily: 'serif',
                            fontSize: _font + 13,
                            fontWeight: FontWeight.w700,
                            color: foreground,
                            height: 1.19,
                          ),
                        ),
                        const SizedBox(height: 17),
                        for (var i = 0; i < _chapter.paragraphs.length; i++)
                          _paragraph(i),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 5),
                child: Column(
                  children: [
                    LinearProgressIndicator(
                      value: (_page + 1) / _chapters.length,
                      color: accent,
                      backgroundColor: foreground.withValues(alpha: 0.16),
                      semanticsLabel: 'Reading progress',
                    ),
                    OverflowBar(
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowAlignment: OverflowBarAlignment.center,
                      children: [
                        TextButton(
                          onPressed: _page == 0 ? null : () => _go(_page - 1),
                          // The theme's disabled grey is dark; on the Night
                          // paper it vanished, so derive it from this paper.
                          style: TextButton.styleFrom(
                            foregroundColor: accent,
                            disabledForegroundColor: _paper.secondary
                                .withValues(alpha: 0.6),
                          ),
                          child: const Text('Previous'),
                        ),
                        Text(
                          'Page ${_page + 1} of ${_chapters.length}',
                          style: TextStyle(color: _paper.secondary),
                        ),
                        if (_page + 1 < _chapters.length)
                          TextButton.icon(
                            onPressed: () => _go(_page + 1),
                            iconAlignment: IconAlignment.end,
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                            ),
                            icon: const Icon(Icons.arrow_forward, size: 15),
                            label: const Text('Next'),
                          )
                        else
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: TextButton.styleFrom(
                              foregroundColor: accent,
                            ),
                            child: const Text('Done'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _paragraph(int index) {
    final paragraph = _chapter.paragraphs[index];
    return Padding(
      key: _keys[index],
      padding: const EdgeInsets.only(bottom: 13),
      child: SelectableText(
        paragraph,
        style: TextStyle(
          fontFamily: 'serif',
          fontSize: _font,
          height: 1.54,
          color: _paper.foreground,
        ),
        contextMenuBuilder: (context, state) =>
            AdaptiveTextSelectionToolbar.buttonItems(
              anchors: state.contextMenuAnchors,
              buttonItems: [
                ...state.contextMenuButtonItems,
                if (_mayShare && !state.textEditingValue.selection.isCollapsed)
                  ContextMenuButtonItem(
                    label: 'Ask about selection',
                    onPressed: () {
                      final excerpt = state.textEditingValue.selection
                          .textInside(paragraph);
                      ContextMenuController.removeAny();
                      _ask(excerpt: excerpt);
                    },
                  ),
              ],
            ),
      ),
    );
  }
}

class _ReaderPreferences extends StatefulWidget {
  const _ReaderPreferences({required this.font, required this.paper});
  final double font;
  final _Paper paper;

  @override
  State<_ReaderPreferences> createState() => _ReaderPreferencesState();
}

class _ReaderPreferencesState extends State<_ReaderPreferences> {
  late double _font = widget.font;
  late _Paper _paper = widget.paper;

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    children: [
      Text(
        'Font and theme',
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 10),
      Text(
        'Text size · ${_font.round()}',
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      Slider(
        value: _font,
        min: 12,
        max: 40,
        divisions: 28,
        label: '${_font.round()}',
        semanticFormatterCallback: (value) => '${value.round()} point text',
        onChanged: (value) => setState(() => _font = value),
      ),
      const Text(
        'Reading theme',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final paper in _Paper.values)
            ChoiceChip(
              label: Text(paper.label),
              selected: _paper == paper,
              onSelected: (_) => setState(() => _paper = paper),
            ),
        ],
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () => Navigator.pop(context, (font: _font, paper: _paper)),
        child: const Text('Save reader preferences'),
      ),
      if (_font != 19 || _paper != _Paper.comfort)
        TextButton(
          onPressed: () => setState(() {
            _font = 19;
            _paper = _Paper.comfort;
          }),
          child: const Text('Reset text and theme'),
        ),
    ],
  );
}

/// Payment choices for checkout. Online methods are simulated in this demo.
class PaymentMethodPicker extends StatelessWidget {
  const PaymentMethodPicker({
    super.key,
    required this.methods,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final List<PaymentMethod> methods;
  final PaymentMethod selected;
  final ValueChanged<PaymentMethod> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Payment method',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      RadioGroup<PaymentMethod>(
        groupValue: selected,
        onChanged: (method) {
          if (enabled && method != null) onChanged(method);
        },
        child: Column(
          children: [
            for (final method in methods)
              RadioListTile<PaymentMethod>(
                key: ValueKey('payment-${method.id}'),
                value: method,
                enabled: enabled,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  method.online ? '${method.label} (demo)' : method.label,
                ),
                subtitle: Text(switch (method) {
                  PaymentMethod.cashOnDelivery =>
                    'Pay the courier when the books arrive.',
                  PaymentMethod.bkash => 'Mobile wallet',
                  PaymentMethod.sslcommerz => 'Card or mobile banking',
                }),
                secondary: PaymentLogo(method),
              ),
          ],
        ),
      ),
    ],
  );
}

/// The payment method's logo (a cash icon for cash on delivery). The logos
/// are credited in assets/publishers/SOURCES.md.
class PaymentLogo extends StatelessWidget {
  const PaymentLogo(
    this.method, {
    super.key,
    this.width = 88,
    this.height = 30,
  });

  final PaymentMethod method;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final asset = switch (method) {
      PaymentMethod.cashOnDelivery => null,
      PaymentMethod.bkash => 'assets/payments/bkash.png',
      PaymentMethod.sslcommerz => 'assets/payments/sslcommerz.png',
    };
    return SizedBox(
      width: width,
      height: height,
      child: asset == null
          ? Align(
              alignment: Alignment.centerRight,
              child: Icon(
                Icons.payments_outlined,
                color: deepGreen,
                size: height * .9,
              ),
            )
          : Image.asset(
              asset,
              fit: BoxFit.contain,
              alignment: Alignment.centerRight,
              cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                  .ceil(),
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
  }
}

/// Explains the simulated gateway and asks the reader to confirm. It never asks
/// for a wallet PIN, OTP or card number.
Future<bool> confirmDemoPayment(
  BuildContext context,
  PaymentMethod method,
  int amount,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: PaymentLogo(method, width: 140, height: 44),
        title: Text('Pay ${money(amount)} with ${method.label} (demo)'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm payment'),
          ),
        ],
      ),
    ) ==
    true;

/// Each step a print order has reached, stamped like a library card.
class _OrderStamps extends StatelessWidget {
  const _OrderStamps({required this.status});

  final String status;

  static const _steps = [
    ('pending', 'Received'),
    ('confirmed', 'Confirmed'),
    ('processing', 'Packed'),
    ('shipped', 'Shipped'),
    ('delivered', 'Delivered'),
  ];

  @override
  Widget build(BuildContext context) {
    if (status == 'cancelled') {
      return const Align(
        alignment: Alignment.centerLeft,
        child: StampLabel('Cancelled', color: ink, angle: -.04),
      );
    }
    final reached = _steps.indexWhere((step) => step.$1 == status);
    return Semantics(
      label: 'Order progress: ${_steps[reached < 0 ? 0 : reached].$2}',
      child: ExcludeSemantics(
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (index, step) in _steps.indexed)
              if (index <= reached)
                StampLabel(step.$2, angle: index.isEven ? -.05 : .04)
              else
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 5,
                  ),
                  child: Text(
                    step.$2,
                    style: BrandType.body(size: 13, color: muted),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
