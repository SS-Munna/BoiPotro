import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'brand.dart';
import 'shelf.dart';
import 'shop.dart';
import 'store.dart';

/// Staff hub: stock, demand, discounts, coupons, campaigns, this week's pick
/// and buyback checks.
class StaffToolsScreen extends StatelessWidget {
  const StaffToolsScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final tools = [
      (
        Icons.inventory_2_outlined,
        'স্টক',
        'Stock',
        'Restock, low-stock warnings',
        InventoryScreen(store: store),
      ),
      (
        Icons.front_hand_outlined,
        'চাহিদা',
        'Demand',
        'Sold-out books readers want',
        DemandScreen(store: store),
      ),
      (
        Icons.local_offer_outlined,
        'ছাড়',
        'Discounts',
        'Sale prices and badges',
        DiscountsScreen(store: store),
      ),
      (
        Icons.confirmation_number_outlined,
        'কুপন',
        'Coupons',
        'Codes for checkout',
        CouponsScreen(store: store),
      ),
      (
        Icons.campaign_outlined,
        'ক্যাম্পেইন',
        'Campaigns',
        'Launch poster and banner',
        CampaignsScreen(store: store),
      ),
      (
        Icons.star_outline_rounded,
        'এই সপ্তাহের বই',
        'This week’s pick',
        'Home’s featured book',
        WeekPickScreen(store: store),
      ),
      (
        Icons.recycling,
        'বাইব্যাক',
        'Buybacks',
        'Check sold-back copies',
        BuybackReviewScreen(store: store),
      ),
      (
        Icons.notes_outlined,
        'বইয়ের বিবরণ',
        'Book descriptions',
        'Update blurbs from the app',
        DescriptionsScreen(store: store),
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Staff tools')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth > 560 ? 3 : 2;
          final width =
              (constraints.maxWidth - 32 - (columns - 1) * 12) / columns;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final (index, tool) in tools.indexed)
                  Entrance.stagger(
                    index,
                    child: SizedBox(
                      width: width,
                      child: Pressable(
                        label: tool.$3,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(builder: (_) => tool.$5),
                        ),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 132),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: index.isEven ? card : paleGreen,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(tool.$1, color: deepGreen),
                              const SizedBox(height: 10),
                              Text(tool.$2, style: BrandType.display(size: 16)),
                              Text(
                                tool.$3,
                                style: BrandType.body(
                                  size: 13,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tool.$4,
                                style: BrandType.body(size: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------ descriptions

class DescriptionsScreen extends StatefulWidget {
  const DescriptionsScreen({super.key, required this.store});
  final Store store;

  @override
  State<DescriptionsScreen> createState() => _DescriptionsScreenState();
}

class _DescriptionsScreenState extends State<DescriptionsScreen> {
  late final Shop _shop = Shop(widget.store);
  late Future<List<({String id, String title})>> _stale = _shop
      .staleDescriptions();
  bool _busy = false;

  Future<void> _update() async {
    setState(() => _busy = true);
    var changed = 0;
    final ok = await attempt(
      context,
      () async => changed = await _shop.refreshDescriptions(),
    );
    if (!mounted) return;
    if (ok) {
      say(context, changed == 1 ? '1 book updated' : '$changed books updated');
    }
    setState(() {
      _busy = false;
      _stale = _shop.staleDescriptions();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Book descriptions')),
    body: FutureBuilder<List<({String id, String title})>>(
      future: _stale,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return QuietState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t check the descriptions',
            body: displayError(snapshot.error!),
          );
        }
        final stale = snapshot.data;
        if (stale == null) return const LoadingStrip();
        if (stale.isEmpty) {
          return const QuietState(
            icon: Icons.check_circle_outline,
            title: 'Every description is up to date',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            BilingualHeading('বিবরণ হালনাগাদ', '${stale.length} to update'),
            const SizedBox(height: 6),
            Text(
              'These books have a newer description in this version of the '
              'app. Updating replaces the text readers see on each book page.',
              style: BrandType.body(size: 14, color: muted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _update,
              icon: const Icon(Icons.sync),
              label: Text(_busy ? 'Updating…' : 'Update ${stale.length} books'),
            ),
            const SizedBox(height: 16),
            for (final book in stale)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.menu_book_outlined, color: muted),
                title: Text(book.title),
              ),
          ],
        );
      },
    ),
  );
}

// ------------------------------------------------------------------ stock

Future<void> showRestock(
  BuildContext context,
  Store store,
  Book book, {
  int sold = 0,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _RestockSheet(store: store, book: book, sold: sold),
);

class _RestockSheet extends StatefulWidget {
  const _RestockSheet({
    required this.store,
    required this.book,
    required this.sold,
  });
  final Store store;
  final Book book;
  final int sold;

  @override
  State<_RestockSheet> createState() => _RestockSheetState();
}

class _RestockSheetState extends State<_RestockSheet> {
  late int _add = math.max(10, ((widget.sold / 30) * 14).ceil());
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    final shop = Shop(widget.store);
    final ok = await attempt(context, () async {
      await shop.setStock(widget.book.id, widget.book.stock + _add);
      if (widget.book.stock == 0) {
        final demand = await shop.demandDoc(widget.book.id).get();
        if (demand.exists) {
          await shop.demandDoc(widget.book.id).update({
            'restockedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
    }, done: '${widget.book.title}: ${widget.book.stock + _add} in stock');
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Restock ${widget.book.title}',
          style: BrandType.display(size: 20),
        ),
        Text(
          '${widget.book.stock} in stock now${widget.sold > 0 ? ' · sold ${widget.sold} in 30 days' : ''}',
          style: BrandType.body(size: 13, color: muted),
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: 'Fewer copies',
              onPressed: _add > 1
                  ? () => setState(() => _add -= _add > 10 ? 5 : 1)
                  : null,
              icon: const Icon(Icons.remove),
            ),
            const SizedBox(width: 18),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Text(
                '+$_add',
                key: ValueKey(_add),
                style: BrandType.display(size: 40, color: green),
              ),
            ),
            const SizedBox(width: 18),
            IconButton.outlined(
              tooltip: 'More copies',
              onPressed: () => setState(() => _add += _add >= 10 ? 5 : 1),
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        Center(
          child: Text('copies', style: BrandType.body(size: 13, color: muted)),
        ),
        const SizedBox(height: 14),
        Text(
          'You’ll be warned when it falls below $lowStock copies. Readers waiting see it back on their wishlist.',
          style: BrandType.body(size: 12, color: muted),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Add $_add copies'),
          ),
        ),
      ],
    ),
  );
}

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.store});
  final Store store;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  late final _shop = Shop(widget.store);
  late final _books = widget.store.books();
  late final _sales = _shop.recentSales().catchError(
    (Object _) => <String, int>{},
  );
  late final _demand = _shop.demandBoard();
  bool _attention = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('স্টক · Stock')),
    body: FutureBuilder<Map<String, int>>(
      future: _sales,
      builder: (context, sales) => StreamBuilder<List<Data>>(
        stream: _demand,
        builder: (context, demand) => StreamBuilder<List<Book>>(
          stream: _books,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return QuietState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn’t load stock',
                body: displayError(snapshot.error!),
              );
            }
            if (!snapshot.hasData) return const LoadingStrip();
            final sold = sales.data ?? const {};
            final wants = {
              for (final d in demand.data ?? const <Data>[])
                d['id'] as String: (d['count'] as num?)?.toInt() ?? 0,
            };
            final print = snapshot.data!.where((b) => b.hasPrint).toList();
            double? daysLeft(Book b) {
              final rate = (sold[b.id] ?? 0) / 30;
              return rate == 0 ? null : b.stock / rate;
            }

            bool needs(Book b) =>
                b.stock <= lowStock || (daysLeft(b) ?? 99) < 7;
            final list = (_attention ? print.where(needs).toList() : print)
              ..sort((a, b) => a.stock.compareTo(b.stock));
            final copies = print.fold(0, (total, b) => total + b.stock);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Text(
                  '$copies copies · ${print.length} titles',
                  style: BrandType.display(size: 20),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('All ${print.length}'),
                      selected: !_attention,
                      onSelected: (_) => setState(() => _attention = false),
                    ),
                    ChoiceChip(
                      label: Text(
                        'Needs attention ${print.where(needs).length}',
                      ),
                      selected: _attention,
                      onSelected: (_) => setState(() => _attention = true),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final (index, book) in list.indexed)
                  Entrance.stagger(
                    index,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 4),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: BookCover(
                          store: widget.store,
                          book: book,
                          width: 36,
                          height: 54,
                        ),
                      ),
                      title: Text(
                        book.title,
                        style: BrandType.body(
                          size: 15,
                          weight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        [
                          book.stock == 0 ? 'Sold out' : '${book.stock} left',
                          if (daysLeft(book) case final d? when book.stock > 0)
                            'about ${d.ceil()} days at this pace',
                          if ((wants[book.id] ?? 0) > 0)
                            '${wants[book.id]} want it',
                        ].join(' · '),
                        style: BrandType.body(
                          size: 12.5,
                          color: book.stock <= lowStock ? saleRed : muted,
                          weight: book.stock <= lowStock
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                      trailing: FilledButton.tonal(
                        onPressed: () => showRestock(
                          context,
                          widget.store,
                          book,
                          sold: sold[book.id] ?? 0,
                        ),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          backgroundColor: paleGreen,
                          foregroundColor: deepGreen,
                        ),
                        child: const Text('Restock'),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class DemandScreen extends StatelessWidget {
  const DemandScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('চাহিদা · Demand')),
    body: StreamBuilder<List<Book>>(
      stream: store.books(),
      builder: (context, books) => StreamBuilder<List<Data>>(
        stream: Shop(store).demandBoard(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return QuietState(
              icon: Icons.cloud_off_outlined,
              title: 'Couldn’t load demand',
              body: displayError(snapshot.error!),
            );
          }
          if (!snapshot.hasData) return const LoadingStrip();
          final list = snapshot.data!
              .where((d) => ((d['count'] as num?) ?? 0) > 0)
              .toList();
          if (list.isEmpty) {
            return const QuietState(
              icon: Icons.front_hand_outlined,
              title: 'No requests yet',
              body: 'When a book sells out, readers can tap “I want this”. Their count shows up here.',
            );
          }
          final byId = {for (final b in books.data ?? const <Book>[]) b.id: b};
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Text(
                'Reprint when a book reaches $restockTarget readers. Everyone on the list sees it back on their wishlist.',
                style: BrandType.body(size: 13, color: muted),
              ),
              const SizedBox(height: 10),
              for (final (index, item) in list.indexed)
                Entrance.stagger(
                  index,
                  child: Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item['title'] as String? ?? '',
                                  style: BrandType.display(size: 16),
                                ),
                              ),
                              Text(
                                '${item['count']} of $restockTarget',
                                style: BrandType.body(
                                  size: 13,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value:
                                  (((item['count'] as num?) ?? 0) /
                                          restockTarget)
                                      .clamp(0, 1)
                                      .toDouble(),
                              minHeight: 8,
                              backgroundColor: paperDeep,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item['restockedAt'] == null
                                      ? (byId[item['id']]?.stock ?? 0) > 0
                                            ? 'Back in stock'
                                            : 'Still sold out'
                                      : 'Restocked ${shortDate((item['restockedAt'] as Timestamp).toDate())}',
                                  style: BrandType.body(size: 12, color: muted),
                                ),
                              ),
                              if (byId[item['id']] != null)
                                TextButton(
                                  onPressed: () => showRestock(
                                    context,
                                    store,
                                    byId[item['id']]!,
                                  ),
                                  child: const Text('Restock'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

// ------------------------------------------------------------------ discounts

class DiscountsScreen extends StatelessWidget {
  const DiscountsScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final shop = Shop(store);
    return Scaffold(
      appBar: AppBar(title: const Text('ছাড় · Discounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => DiscountEditor(store: store)),
        ),
        icon: const Icon(Icons.add),
        label: const Text('New discount'),
      ),
      body: StreamBuilder<List<Book>>(
        stream: store.books(),
        builder: (context, books) => StreamBuilder<List<Data>>(
          stream: shop.discounts(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return QuietState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn’t load discounts',
                body: displayError(snapshot.error!),
              );
            }
            if (!snapshot.hasData) return const LoadingStrip();
            if (snapshot.data!.isEmpty) {
              return const QuietState(
                icon: Icons.local_offer_outlined,
                title: 'No discounts yet',
                body: 'Make one for a festival, an author or readers who saved a book.',
              );
            }
            final all = books.data ?? const <Book>[];
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              children: [
                for (final (index, item) in snapshot.data!.indexed)
                  Entrance.stagger(
                    index,
                    child: _DiscountTile(
                      item: item,
                      live: all
                          .where((b) => b.saleId == item['id'] && b.onSale)
                          .length,
                      end: item['active'] == true
                          ? () => attempt(
                              context,
                              () => shop.endDiscount(item['id'] as String, all),
                              done:
                                  'Discount ended · prices are back to normal',
                            )
                          : null,
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DiscountTile extends StatelessWidget {
  const _DiscountTile({required this.item, required this.live, this.end});
  final Data item;
  final int live;
  final VoidCallback? end;

  @override
  Widget build(BuildContext context) {
    final kind = SaleKind.parse(item['kind']);
    final percent = (item['percent'] as num?)?.toInt() ?? 0;
    final amount = (item['amount'] as num?)?.toInt() ?? 0;
    final ends = (item['endsAt'] as Timestamp?)?.toDate();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            SaleSeal(
              percent: percent > 0 ? percent : 0,
              kind: kind,
              word: percent > 0
                  ? (item['word'] as String?)?.isNotEmpty == true
                        ? item['word'] as String
                        : null
                  : '৳${amount ~/ 100}',
              size: 54,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['name'] as String? ?? 'Discount',
                    style: BrandType.display(size: 16),
                  ),
                  Text(
                    '${percent > 0 ? '$percent% off' : '${money(amount)} off'} · ${_scopeLabel(item)}',
                    style: BrandType.body(size: 12.5, color: muted),
                  ),
                  Text(
                    item['active'] == true
                        ? '$live book${live == 1 ? '' : 's'} on sale now${ends == null ? '' : ' · ends ${shortDate(ends)}'}'
                        : 'Ended',
                    style: BrandType.body(
                      size: 12.5,
                      weight: FontWeight.w700,
                      color: item['active'] == true ? green : muted,
                    ),
                  ),
                ],
              ),
            ),
            if (end != null)
              TextButton(onPressed: end, child: const Text('End')),
          ],
        ),
      ),
    );
  }

  static String _scopeLabel(Data item) => switch (item['scope']) {
    'store' => 'whole shop',
    'author' => 'author: ${item['scopeValue']}',
    'category' => 'category: ${item['scopeValue']}',
    'wishlist' => '♥ readers who saved',
    _ => 'chosen books',
  };
}

class DiscountEditor extends StatefulWidget {
  const DiscountEditor({super.key, required this.store});
  final Store store;

  @override
  State<DiscountEditor> createState() => _DiscountEditorState();
}

class _DiscountEditorState extends State<DiscountEditor> {
  late final _shop = Shop(widget.store);
  late final _books = widget.store.books();
  late final _saves = _shop.wishlistCounts().catchError(
    (Object _) => <String, int>{},
  );
  final _name = TextEditingController(text: 'Winter reading sale');
  final _value = TextEditingController(text: '16');
  final _word = TextEditingController(text: 'বিশেষ');
  String _scope = 'store';
  final _picked = <String>{};
  bool _percent = true;
  String _kind = 'special';
  late DateTimeRange _dates = DateTimeRange(
    start: DateTime.now(),
    end: DateTime(DateTime.now().year, 12, 16, 23, 59).isAfter(DateTime.now())
        ? DateTime(DateTime.now().year, 12, 16, 23, 59)
        : DateTime.now().add(const Duration(days: 7)),
  );
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _word.dispose();
    super.dispose();
  }

  List<Book> _matching(List<Book> books) {
    final print = books.where((b) => b.hasPrint);
    return switch (_scope) {
      'store' => print.toList(),
      'author' => print.where((b) => _picked.contains(b.author)).toList(),
      'category' => print.where((b) => b.genres.any(_picked.contains)).toList(),
      _ => print.where((b) => _picked.contains(b.id)).toList(),
    };
  }

  SaleSpec get _spec {
    final value = int.tryParse(_value.text.trim()) ?? 0;
    return SaleSpec(
      kind: _scope == 'wishlist' ? 'wishlist' : _kind,
      word: _scope == 'wishlist'
          ? ''
          : _kind == 'special'
          ? _word.text.trim()
          : '',
      percent: _percent ? value.clamp(0, 50) : 0,
      amount: _percent ? 0 : value * 100,
      startsAt: _dates.start,
      endsAt: DateTime(
        _dates.end.year,
        _dates.end.month,
        _dates.end.day,
        23,
        59,
      ),
    );
  }

  Future<void> _save(List<Book> books) async {
    final matching = _matching(books);
    if (matching.isEmpty || (int.tryParse(_value.text.trim()) ?? 0) <= 0) {
      return;
    }
    setState(() => _busy = true);
    var applied = 0;
    final ok = await attempt(context, () async {
      applied = await _shop.applyDiscount(
        name: _name.text.trim().isEmpty ? 'Discount' : _name.text.trim(),
        scope: _scope,
        scopeValue: _picked.take(5).join(', '),
        books: matching,
        spec: _spec,
      );
    });
    if (!mounted) return;
    if (ok) {
      say(context, 'Discount on $applied book${applied == 1 ? '' : 's'}');
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New discount')),
    body: StreamBuilder<List<Book>>(
      stream: _books,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LoadingStrip();
        final books = snapshot.data!;
        final matching = _matching(books);
        final sample = matching.firstOrNull;
        final value = int.tryParse(_value.text.trim()) ?? 0;
        final authors = {for (final b in books) b.author}.toList()..sort();
        final genres = {for (final b in books) ...b.genres}.toList()..sort();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name (only staff see this)',
              ),
            ),
            const SizedBox(height: 18),
            Text('Which books?', style: BrandType.display(size: 16)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (id, label) in const [
                  ('store', 'Whole shop'),
                  ('author', 'Author'),
                  ('category', 'Category'),
                  ('books', 'Chosen books'),
                  ('wishlist', '♥ On wishlists'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _scope == id,
                    onSelected: (_) => setState(() {
                      _scope = id;
                      _picked.clear();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_scope == 'author')
              _Picker(
                options: {for (final a in authors) a: a},
                picked: _picked,
                changed: () => setState(() {}),
              ),
            if (_scope == 'category')
              _Picker(
                options: {for (final g in genres) g: g},
                picked: _picked,
                changed: () => setState(() {}),
              ),
            if (_scope == 'books' || _scope == 'wishlist')
              FutureBuilder<Map<String, int>>(
                future: _saves,
                builder: (context, saves) => _Picker(
                  options: {
                    for (final b in books.where((b) => b.hasPrint))
                      b.id: _scope == 'wishlist' && (saves.data?[b.id] ?? 0) > 0
                          ? '${b.title} · ♥ ${saves.data![b.id]}'
                          : b.title,
                  },
                  picked: _picked,
                  changed: () => setState(() {}),
                ),
              ),
            if (_scope == 'wishlist')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Readers who saved these books get the price and a ♥ FOR YOU seal. Everyone else sees the normal price.',
                  style: BrandType.body(size: 12.5, color: muted),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Applies to ${matching.length} title${matching.length == 1 ? '' : 's'}. Books with their own discount keep the bigger one.',
                style: BrandType.body(
                  size: 12.5,
                  weight: FontWeight.w600,
                  color: green,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text('How much off?', style: BrandType.display(size: 16)),
            const SizedBox(height: 8),
            Row(
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('%')),
                    ButtonSegment(value: false, label: Text('৳')),
                  ],
                  selected: {_percent},
                  onSelectionChanged: (v) => setState(() => _percent = v.first),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _value,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: _percent
                          ? 'Percent (up to 50)'
                          : 'Taka off each book',
                    ),
                  ),
                ),
              ],
            ),
            if (_scope != 'wishlist') ...[
              const SizedBox(height: 18),
              Text('Badge on covers', style: BrandType.display(size: 16)),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (id, label, note) in const [
                    ('regular', 'Regular', 'Red seal'),
                    ('special', 'Special', 'Flag seal for festivals'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: id == 'regular' ? 10 : 0,
                        ),
                        child: _BadgeChoice(
                          selected: _kind == id,
                          seal: SaleSeal(
                            percent: _percent ? value.clamp(0, 50) : 10,
                            kind: SaleKind.parse(id),
                            word: id == 'special' ? _word.text.trim() : null,
                            size: 52,
                          ),
                          label: label,
                          note: note,
                          select: () => setState(() => _kind = id),
                        ),
                      ),
                    ),
                ],
              ),
              if (_kind == 'special')
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: TextField(
                    controller: _word,
                    maxLength: 12,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Word on the seal',
                      hintText: 'বিশেষ',
                    ),
                  ),
                ),
            ],
            const SizedBox(height: 14),
            Text('When', style: BrandType.display(size: 16)),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime.now().subtract(const Duration(days: 1)),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                  initialDateRange: _dates,
                );
                if (picked != null) setState(() => _dates = picked);
              },
              icon: const Icon(Icons.date_range_outlined),
              label: Text(
                '${shortDate(_dates.start)} – ${shortDate(_dates.end)}',
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rules',
                    style: BrandType.body(size: 13, weight: FontWeight.w700),
                  ),
                  for (final rule in const [
                    'Two discounts on one book: the reader gets the bigger one, never both.',
                    'Coupons still work: a coupon applies after this discount.',
                    'Never more than half off: prices stop at 50% of the list price.',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '· $rule',
                        style: BrandType.body(size: 12.5, color: muted),
                      ),
                    ),
                ],
              ),
            ),
            if (sample != null && value > 0) ...[
              const SizedBox(height: 16),
              Text(
                'Readers will see',
                style: BrandType.body(size: 13, color: muted),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: BookCover(
                          store: widget.store,
                          book: sample,
                          width: 56,
                          height: 84,
                        ),
                      ),
                      Positioned(
                        right: -14,
                        top: -12,
                        child: SaleSeal(
                          key: ValueKey(
                            '${_spec.kind}${_spec.word}$value$_percent',
                          ),
                          percent:
                              ((sample.printPrice! -
                                          _spec.priceFor(sample.printPrice!)) *
                                      100 /
                                      sample.printPrice!)
                                  .round(),
                          kind: SaleKind.parse(_spec.kind),
                          word: _spec.word.isEmpty ? null : _spec.word,
                          size: 38,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sample.title, style: BrandType.display(size: 15)),
                        PriceTag(
                          price: money(_spec.priceFor(sample.printPrice!)),
                          was: money(sample.printPrice!),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy || matching.isEmpty || value <= 0
                  ? null
                  : () => _save(books),
              child: Text(
                _busy
                    ? 'Applying…'
                    : _dates.start.isAfter(DateTime.now())
                    ? 'Schedule discount'
                    : 'Start discount',
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _Picker extends StatelessWidget {
  const _Picker({
    required this.options,
    required this.picked,
    required this.changed,
  });
  final Map<String, String> options;
  final Set<String> picked;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final entry in options.entries)
        FilterChip(
          label: Text(entry.value),
          selected: picked.contains(entry.key),
          onSelected: (on) {
            on ? picked.add(entry.key) : picked.remove(entry.key);
            changed();
          },
        ),
    ],
  );
}

class _BadgeChoice extends StatelessWidget {
  const _BadgeChoice({
    required this.selected,
    required this.seal,
    required this.label,
    required this.note,
    required this.select,
  });
  final bool selected;
  final Widget seal;
  final String label, note;
  final VoidCallback select;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? paleGreen : paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected ? green : line,
          width: selected ? 1.8 : 1,
        ),
      ),
      child: InkWell(
        onTap: select,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              seal,
              const SizedBox(height: 6),
              Text(
                label,
                style: BrandType.body(size: 14, weight: FontWeight.w700),
              ),
              Text(
                note,
                textAlign: TextAlign.center,
                style: BrandType.body(size: 11.5, color: muted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------------ coupons

class CouponsScreen extends StatefulWidget {
  const CouponsScreen({super.key, required this.store});
  final Store store;

  @override
  State<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends State<CouponsScreen> {
  late final _shop = Shop(widget.store);
  late final _coupons = _shop.coupons();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('কুপন · Coupons')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => CouponEditor(store: widget.store)),
      ),
      icon: const Icon(Icons.add),
      label: const Text('Make a coupon'),
    ),
    body: StreamBuilder<List<Coupon>>(
      stream: _coupons,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return QuietState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t load coupons',
            body: displayError(snapshot.error!),
          );
        }
        if (!snapshot.hasData) return const LoadingStrip();
        final list = snapshot.data!
            .where((c) => c.audience != 'reader')
            .toList();
        if (list.isEmpty) {
          return const QuietState(
            icon: Icons.confirmation_number_outlined,
            title: 'No coupons yet',
            body: 'Try PROTHOM (free delivery on a first order) or BIJOY71 (৳71 off over ৳700).',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            for (final (index, coupon) in list.indexed)
              Entrance.stagger(
                index,
                child: Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: coupon.live ? green : line,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                coupon.code,
                                style: BrandType.body(
                                  size: 15,
                                  weight: FontWeight.w800,
                                  color: coupon.live ? green : muted,
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Switch(
                              value: coupon.active,
                              onChanged: (on) => attempt(
                                context,
                                () => _shop.setCouponActive(coupon.code, on),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${coupon.summary}${coupon.minOrder > 0 ? ' on orders over ${money(coupon.minOrder)}' : ''}',
                          style: BrandType.body(
                            size: 14,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${coupon.audienceLabel} · ${coupon.endsAt == null ? '' : 'ends ${shortDate(coupon.endsAt!)}'}${coupon.note.isEmpty ? '' : ' · ${coupon.note}'}',
                          style: BrandType.body(size: 12.5, color: muted),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: coupon.limit == 0
                                ? 0
                                : (coupon.used / coupon.limit).clamp(0, 1),
                            minHeight: 6,
                            backgroundColor: paperDeep,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Used ${coupon.used} of ${coupon.limit}',
                          style: BrandType.body(size: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class CouponEditor extends StatefulWidget {
  const CouponEditor({super.key, required this.store});
  final Store store;

  @override
  State<CouponEditor> createState() => _CouponEditorState();
}

class _CouponEditorState extends State<CouponEditor> {
  late final _shop = Shop(widget.store);
  final _code = TextEditingController(text: 'BIJOY71');
  final _value = TextEditingController(text: '71');
  final _gift = TextEditingController(text: 'Boi Potro tote bag');
  final _min = TextEditingController(text: '700');
  final _limit = TextEditingController(text: '300');
  final _note = TextEditingController();
  String _kind = 'amount';
  String _audience = 'everyone';
  late DateTimeRange _dates = DateTimeRange(
    start: DateTime.now(),
    end: DateTime.now().add(const Duration(days: 14)),
  );
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _value, _gift, _min, _limit, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Coupon _coupon() => Coupon(
    code: _code.text.trim().toUpperCase(),
    kind: _kind,
    value: switch (_kind) {
      'percent' => (int.tryParse(_value.text) ?? 0).clamp(1, 90),
      'amount' => (int.tryParse(_value.text) ?? 0) * 100,
      _ => 0,
    },
    gift: _gift.text.trim(),
    minOrder: (int.tryParse(_min.text) ?? 0) * 100,
    audience: _audience,
    limit: math.max(1, int.tryParse(_limit.text) ?? 1),
    startsAt: _dates.start.subtract(const Duration(minutes: 1)),
    endsAt: DateTime(_dates.end.year, _dates.end.month, _dates.end.day, 23, 59),
    note: _note.text.trim(),
  );

  bool get _valid =>
      RegExp(r'^[A-Z0-9]{3,16}$').hasMatch(_code.text.trim().toUpperCase()) &&
      (_kind == 'delivery' ||
          (_kind == 'gift'
              ? _gift.text.trim().isNotEmpty
              : (int.tryParse(_value.text) ?? 0) > 0));

  Future<void> _create() async {
    setState(() => _busy = true);
    final coupon = _coupon();
    final existing = await _shop.db
        .collection('coupons')
        .doc(coupon.code)
        .get()
        .then((d) => d.exists, onError: (_) => false);
    if (!mounted) return;
    if (existing) {
      say(context, '${coupon.code} already exists. Pick another code.');
      setState(() => _busy = false);
      return;
    }
    final ok = await attempt(
      context,
      () => _shop.saveCoupon(coupon),
      done: '${coupon.code} is ready',
    );
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  Future<void> _fifty() async {
    setState(() => _busy = true);
    var codes = <String>[];
    final ok = await attempt(context, () async {
      codes = await _shop.generateCoupons(_coupon(), 50);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('50 single-use codes'),
        content: SizedBox(
          width: 320,
          height: 320,
          child: SingleChildScrollView(child: SelectableText(codes.join('\n'))),
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: codes.join('\n'))),
            child: const Text('Copy all'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Make a coupon')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        TextField(
          controller: _code,
          textCapitalization: TextCapitalization.characters,
          maxLength: 16,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Code readers type at checkout',
            helperText: 'Letters and numbers, 3–16 long',
            suffixIcon: IconButton(
              tooltip: 'Make one',
              onPressed: () => setState(
                () => _code.text = randomCode('BP').replaceAll('-', ''),
              ),
              icon: const Icon(Icons.casino_outlined),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('It gives', style: BrandType.display(size: 16)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (id, label) in const [
              ('percent', '% off'),
              ('amount', '৳ off'),
              ('delivery', 'Free delivery'),
              ('gift', 'Free gift'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _kind == id,
                onSelected: (_) => setState(() => _kind = id),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (_kind == 'percent' || _kind == 'amount')
          TextField(
            controller: _value,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: _kind == 'percent' ? 'Percent off' : 'Taka off',
              prefixText: _kind == 'amount' ? '৳ ' : null,
            ),
          ),
        if (_kind == 'gift')
          TextField(
            controller: _gift,
            maxLength: 80,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Gift in the parcel'),
          ),
        const SizedBox(height: 14),
        Text('Who can use it', style: BrandType.display(size: 16)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (id, label) in const [
              ('everyone', 'Everyone'),
              ('first', 'First order only'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _audience == id,
                onSelected: (_) => setState(() => _audience = id),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _min,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Min. order',
                  prefixText: '৳ ',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _limit,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Total uses'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Each reader can use a code once.',
          style: BrandType.body(size: 12, color: muted),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime.now().subtract(const Duration(days: 1)),
              lastDate: DateTime.now().add(const Duration(days: 730)),
              initialDateRange: _dates,
            );
            if (picked != null) setState(() => _dates = picked);
          },
          icon: const Icon(Icons.date_range_outlined),
          label: Text(
            'Valid ${shortDate(_dates.start)} – ${shortDate(_dates.end)}',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Note for staff (optional)',
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle, color: green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'AT CHECKOUT  ${_code.text.trim().toUpperCase()} applied · ${_coupon().summary}',
                  style: BrandType.body(size: 13, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy || !_valid ? null : _create,
          child: Text(_busy ? 'Saving…' : 'Create coupon'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy || !_valid ? null : _fifty,
          child: Text(
            'Or make 50 single-use codes starting ${_code.text.trim().toUpperCase()}-',
          ),
        ),
      ],
    ),
  );
}

// ------------------------------------------------------------------ campaigns

/// The launch poster readers see when the app opens.
class CampaignPoster extends StatelessWidget {
  const CampaignPoster({
    super.key,
    required this.campaign,
    this.percent = 0,
    this.onShop,
    this.onClose,
  });
  final Campaign campaign;
  final int percent;
  final VoidCallback? onShop, onClose;

  @override
  Widget build(BuildContext context) {
    final (background, sun, text) = campaignTone(campaign.tone);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: ColoredBox(
        color: background,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 60,
              child: Center(
                child: Entrance(
                  offset: 50,
                  delay: const Duration(milliseconds: 120),
                  child: Container(
                    width: 190,
                    height: 190,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          sun.withValues(alpha: .45),
                          sun.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SpineMark(height: 26, color: text, ribbon: marigold),
                  const SizedBox(height: 10),
                  if (campaign.kicker.isNotEmpty)
                    Text(
                      campaign.kicker.toUpperCase(),
                      textAlign: TextAlign.center,
                      style: BrandType.label(
                        color: text.withValues(alpha: .85),
                      ),
                    ),
                  const SizedBox(height: 70),
                  Entrance(
                    delay: const Duration(milliseconds: 260),
                    child: Text(
                      campaign.headline,
                      textAlign: TextAlign.center,
                      style: BrandType.display(
                        size: 30,
                        color: text,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (percent > 0)
                    Entrance(
                      delay: const Duration(milliseconds: 380),
                      child: Text(
                        '$percent% ছাড়',
                        style: BrandType.display(
                          size: 46,
                          weight: FontWeight.w800,
                          color: text,
                        ),
                      ),
                    ),
                  if (campaign.body.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        campaign.body,
                        textAlign: TextAlign.center,
                        style: BrandType.body(
                          size: 14,
                          color: text.withValues(alpha: .9),
                          height: 1.45,
                        ),
                      ),
                    ),
                  if (campaign.coupon.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: text.withValues(alpha: .7),
                            width: 1.4,
                          ),
                        ),
                        child: Text(
                          'Code ${campaign.coupon}',
                          style: BrandType.body(
                            size: 14,
                            weight: FontWeight.w800,
                            color: text,
                            letterSpacing: 1,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onShop,
                      style: FilledButton.styleFrom(
                        backgroundColor: campaign.tone == 'marigold'
                            ? ink
                            : Colors.white,
                        foregroundColor: campaign.tone == 'marigold'
                            ? Colors.white
                            : background,
                      ),
                      child: Text(campaign.button),
                    ),
                  ),
                  TextButton(
                    onPressed: onClose,
                    style: TextButton.styleFrom(foregroundColor: text),
                    child: const Text('Not now'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the first live campaign's poster when its frequency allows.
Future<void> maybeShowLaunchPoster(
  BuildContext context,
  Store store, {
  required int bestPercent,
  required VoidCallback onShop,
}) async {
  final shop = Shop(store);
  try {
    final campaign = (await shop.liveCampaigns()).firstOrNull;
    if (campaign == null || !context.mounted) return;
    final seen = await shop.seenCampaign(campaign.id);
    final now = DateTime.now();
    final due = switch (campaign.frequency) {
      'once' => seen == null,
      'daily' => seen == null || now.difference(seen).inHours >= 20,
      _ => true,
    };
    if (!due || !context.mounted || _shownThisSession.contains(campaign.id)) {
      return;
    }
    _shownThisSession.add(campaign.id);
    shop.markCampaignSeen(campaign.id).ignore();
    if (store.auth.currentUser != null) {
      shop.countCampaign(campaign.id, 'views').ignore();
    }
    final shopNow = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close poster',
      barrierColor: const Color(0x99000000),
      transitionDuration: const Duration(milliseconds: 380),
      transitionBuilder: (context, animation, _, child) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween(begin: .9, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: child,
        ),
      ),
      pageBuilder: (context, _, _) => SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Material(
                type: MaterialType.transparency,
                child: SingleChildScrollView(
                  child: CampaignPoster(
                    campaign: campaign,
                    percent: bestPercent,
                    onShop: () => Navigator.pop(context, true),
                    onClose: () => Navigator.pop(context, false),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (shopNow == true) {
      if (store.auth.currentUser != null) {
        shop.countCampaign(campaign.id, 'clicks').ignore();
      }
      onShop();
    }
  } catch (_) {
    // A missing poster never blocks the shop.
  }
}

final _shownThisSession = <String>{};

class CampaignsScreen extends StatelessWidget {
  const CampaignsScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ক্যাম্পেইন · Campaigns')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => CampaignEditor(store: store)),
      ),
      icon: const Icon(Icons.add),
      label: const Text('New campaign'),
    ),
    body: StreamBuilder<List<Campaign>>(
      stream: Shop(store).campaigns(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return QuietState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t load campaigns',
            body: displayError(snapshot.error!),
          );
        }
        if (!snapshot.hasData) return const LoadingStrip();
        if (snapshot.data!.isEmpty) {
          return const QuietState(
            icon: Icons.campaign_outlined,
            title: 'No campaigns yet',
            body: 'A campaign shows a poster when the app opens and sets the Home banner. Start with a seasonal sale.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            for (final (index, c) in snapshot.data!.indexed)
              Entrance.stagger(
                index,
                child: Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                    title: Text(c.headline, style: BrandType.display(size: 16)),
                    subtitle: Text(
                      '${c.status == 'live'
                          ? 'Live'
                          : c.status == 'draft'
                          ? 'Draft'
                          : 'Ended'}'
                      '${c.startsAt == null ? '' : ' · ${shortDate(c.startsAt!)}'}${c.endsAt == null ? '' : ' – ${shortDate(c.endsAt!)}'}'
                      ' · seen by ${c.views} · ${c.clicks} tapped through',
                      style: BrandType.body(size: 12.5, color: muted),
                    ),
                    leading: Icon(
                      c.status == 'live'
                          ? Icons.campaign
                          : Icons.edit_calendar_outlined,
                      color: c.status == 'live' ? green : muted,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            CampaignEditor(store: store, campaign: c),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class CampaignEditor extends StatefulWidget {
  const CampaignEditor({super.key, required this.store, this.campaign});
  final Store store;
  final Campaign? campaign;

  @override
  State<CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends State<CampaignEditor> {
  late final c = widget.campaign;
  late final _kicker = TextEditingController(text: c?.kicker ?? 'Limited time');
  late final _headline = TextEditingController(
    text: c?.headline ?? 'শীতের বই উৎসব',
  );
  late final _body = TextEditingController(
    text: c?.body ?? 'A free bookmark in every order.',
  );
  late final _button = TextEditingController(
    text: c?.button ?? 'দেখুন · Shop the sale',
  );
  late final _coupon = TextEditingController(text: c?.coupon ?? '');
  late String _tone = c?.tone ?? 'ink';
  late String _frequency = c?.frequency ?? 'daily';
  late String _status = c?.status ?? 'draft';
  late DateTimeRange _dates = DateTimeRange(
    start: c?.startsAt ?? DateTime.now(),
    end: c?.endsAt ?? DateTime.now().add(const Duration(days: 13)),
  );
  bool _busy = false;

  @override
  void dispose() {
    for (final t in [_kicker, _headline, _body, _button, _coupon]) {
      t.dispose();
    }
    super.dispose();
  }

  Campaign get _preview => Campaign(
    id: c?.id ?? 'preview',
    headline: _headline.text.trim().isEmpty
        ? 'Headline'
        : _headline.text.trim(),
    kicker: _kicker.text.trim(),
    body: _body.text.trim(),
    button: _button.text.trim().isEmpty ? 'Shop now' : _button.text.trim(),
    tone: _tone,
    coupon: _coupon.text.trim().toUpperCase(),
    frequency: _frequency,
    status: _status,
  );

  Future<void> _save() async {
    if (_headline.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => Shop(widget.store).saveCampaign(c?.id, {
        'headline': _headline.text.trim(),
        'kicker': _kicker.text.trim(),
        'body': _body.text.trim(),
        'button': _button.text.trim().isEmpty
            ? 'Shop now'
            : _button.text.trim(),
        'tone': _tone,
        'bookId': '',
        'coupon': _coupon.text.trim().toUpperCase(),
        'frequency': _frequency,
        'status': _status,
        'startsAt': Timestamp.fromDate(_dates.start),
        'endsAt': Timestamp.fromDate(
          DateTime(_dates.end.year, _dates.end.month, _dates.end.day, 23, 59),
        ),
        if (c != null) 'views': c!.views,
        if (c != null) 'clicks': c!.clicks,
      }),
      done: _status == 'live' ? 'Campaign is live' : 'Campaign saved',
    );
    if (!mounted) return;
    ok ? Navigator.pop(context) : setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(c == null ? 'New campaign' : 'Edit campaign')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: CampaignPoster(
              key: ValueKey(_tone),
              campaign: _preview,
              percent: 0,
            ),
          ),
        ),
        if (c != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Poster seen by ${c!.views} readers · ${c!.clicks} tapped through',
              textAlign: TextAlign.center,
              style: BrandType.body(size: 13, weight: FontWeight.w600),
            ),
          ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          children: [
            for (final (id, label) in const [
              ('ink', 'Charcoal'),
              ('green', 'Green'),
              ('marigold', 'Marigold'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _tone == id,
                onSelected: (_) => setState(() => _tone = id),
              ),
          ],
        ),
        const SizedBox(height: 12),
        for (final (controller, label, max) in [
          (_kicker, 'Small line on top', 60),
          (_headline, 'Headline (Bangla)', 80),
          (_body, 'Line under the headline', 240),
          (_button, 'Button', 40),
          (_coupon, 'Linked coupon code (optional)', 24),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: TextField(
              controller: controller,
              maxLength: max,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: label, counterText: ''),
            ),
          ),
        Text('Show when the app opens', style: BrandType.display(size: 15)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'once', label: Text('Once')),
            ButtonSegment(value: 'daily', label: Text('Once a day')),
            ButtonSegment(value: 'always', label: Text('Every open')),
          ],
          selected: {_frequency},
          onSelectionChanged: (v) => setState(() => _frequency = v.first),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime.now().subtract(const Duration(days: 30)),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: _dates,
            );
            if (picked != null) setState(() => _dates = picked);
          },
          icon: const Icon(Icons.date_range_outlined),
          label: Text('${shortDate(_dates.start)} – ${shortDate(_dates.end)}'),
        ),
        const SizedBox(height: 14),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'draft', label: Text('Draft')),
            ButtonSegment(value: 'live', label: Text('Live')),
            ButtonSegment(value: 'ended', label: Text('Ended')),
          ],
          selected: {_status},
          onSelectionChanged: (v) => setState(() => _status = v.first),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Saving…' : 'Save campaign'),
        ),
        const SizedBox(height: 8),
        Text(
          'A live campaign sets the Home banner and shows this poster when readers open the app.',
          style: BrandType.body(size: 12, color: muted),
        ),
      ],
    ),
  );
}

// ------------------------------------------------------------------ week's pick

class WeekPickScreen extends StatefulWidget {
  const WeekPickScreen({super.key, required this.store});
  final Store store;

  @override
  State<WeekPickScreen> createState() => _WeekPickScreenState();
}

class _WeekPickScreenState extends State<WeekPickScreen> {
  late final _shop = Shop(widget.store);
  late final _books = widget.store.books();
  late final _home = _shop.homeSettings.get();
  final _note = TextEditingController();
  String? _picked;
  bool _loaded = false;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('এই সপ্তাহের বই')),
    body: FutureBuilder<DocumentSnapshot<Data>>(
      future: _home,
      builder: (context, home) {
        if (home.hasData && !_loaded) {
          _loaded = true;
          _picked = home.data!.data()?['weekPickId'] as String?;
          _note.text = home.data!.data()?['weekPickNote'] as String? ?? '';
        }
        return StreamBuilder<List<Book>>(
          stream: _books,
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const LoadingStrip();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Text(
                  'Pick the book Home features this week.',
                  style: BrandType.body(size: 13, color: muted),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _note,
                  maxLength: 300,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Why we love it (shows on Home)',
                  ),
                ),
                RadioGroup<String>(
                  groupValue: _picked,
                  onChanged: (v) => setState(() => _picked = v),
                  child: Column(
                    children: [
                      for (final book in snapshot.data!)
                        RadioListTile<String>(
                          value: book.id,
                          title: Text(book.title),
                          subtitle: Text(book.author),
                          secondary: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: BookCover(
                              store: widget.store,
                              book: book,
                              width: 30,
                              height: 45,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _picked == null || _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          await attempt(
                            context,
                            () =>
                                _shop.setWeekPick(_picked!, _note.text.trim()),
                            done: 'Home now features this book',
                          );
                          if (mounted) setState(() => _busy = false);
                        },
                  child: const Text('Save this week’s pick'),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

// ------------------------------------------------------------------ buyback

class BuybackReviewScreen extends StatelessWidget {
  const BuybackReviewScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final shop = Shop(store);
    return Scaffold(
      appBar: AppBar(title: const Text('বাইব্যাক · Buybacks')),
      body: StreamBuilder<List<Book>>(
        stream: store.books(),
        builder: (context, books) => StreamBuilder<List<Data>>(
          stream: shop.buybackQueue(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return QuietState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn’t load buybacks',
                body: displayError(snapshot.error!),
              );
            }
            if (!snapshot.hasData) return const LoadingStrip();
            if (snapshot.data!.isEmpty) {
              return const QuietState(
                icon: Icons.recycling,
                title: 'Nothing to check',
                body: 'Sell-back requests from readers appear here.',
              );
            }
            final byId = {
              for (final b in books.data ?? const <Book>[]) b.id: b,
            };
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                for (final (index, item) in snapshot.data!.indexed)
                  Entrance.stagger(
                    index,
                    child: Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['title'] as String? ?? '',
                              style: BrandType.display(size: 16),
                            ),
                            Text(
                              '${item['name']} · ${conditionLabel(item['condition'] as String? ?? '')} · pays ${money((item['offer'] as num?)?.toInt() ?? 0)} as ${item['payout'] == 'credit' ? 'store credit' : 'bKash (demo)'}',
                              style: BrandType.body(size: 12.5, color: muted),
                            ),
                            if (byId[item['bookId']]?.printPrice
                                case final price?)
                              Text(
                                'Resells pre-loved at ${money(percentOf(price, resaleShare))}',
                                style: BrandType.body(
                                  size: 12.5,
                                  color: green,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                TextButton(
                                  onPressed: () => attempt(
                                    context,
                                    () => shop.rejectBuyback(
                                      item['id'] as String,
                                    ),
                                    done: 'Rejected',
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: saleRed,
                                  ),
                                  child: const Text('Reject'),
                                ),
                                const Spacer(),
                                FilledButton(
                                  onPressed: byId[item['bookId']] == null
                                      ? null
                                      : () async {
                                          var result = '';
                                          final ok = await attempt(
                                            context,
                                            () async {
                                              result = await shop.acceptBuyback(
                                                item,
                                                byId[item['bookId']]!,
                                              );
                                            },
                                          );
                                          if (ok && context.mounted) {
                                            say(
                                              context,
                                              'Accepted · listed as pre-loved · paid with $result',
                                            );
                                          }
                                        },
                                  child: const Text('Accept and list'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
