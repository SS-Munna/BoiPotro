import 'package:flutter/material.dart';

import 'brand.dart';
import 'commerce.dart';
import 'shelf.dart';
import 'shop.dart';
import 'store.dart';

/// Saved books, price drops, wishlist-only offers and back-in-stock news.
class WishlistScreen extends StatefulWidget {
  const WishlistScreen({
    super.key,
    required this.store,
    required this.openBook,
    required this.requireSignIn,
  });

  final Store store;
  final ValueChanged<Book> openBook;
  final Future<bool> Function() requireSignIn;

  @override
  State<WishlistScreen> createState() => _WishlistScreenState();
}

class _WishlistScreenState extends State<WishlistScreen> {
  late final _shop = Shop(widget.store);
  late final _books = widget.store.books();
  Stream<List<Data>>? _saved;

  @override
  void initState() {
    super.initState();
    if (widget.store.auth.currentUser != null) _saved = _shop.wishlist();
  }

  Future<void> _signIn() async {
    if (await widget.requireSignIn() && mounted) {
      setState(() => _saved = _shop.wishlist());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('পছন্দের বই · Wishlist')),
    body: _saved == null
        ? QuietState(
            icon: Icons.favorite_border,
            title: 'Log in to keep a wishlist',
            body: 'Save books with ♡ and we’ll tell you when prices drop.',
            action: 'Log in',
            onAction: _signIn,
          )
        : StreamBuilder<List<Data>>(
            stream: _saved,
            builder: (context, saved) => StreamBuilder<List<Book>>(
              stream: _books,
              builder: (context, books) {
                final error = saved.error ?? books.error;
                if (error != null) {
                  return QuietState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Couldn’t load your wishlist',
                    body: displayError(error),
                  );
                }
                if (!saved.hasData || !books.hasData) {
                  return const LoadingStrip();
                }
                final byId = {for (final b in books.data!) b.id: b};
                final items = [
                  for (final entry in saved.data!)
                    if (byId[entry['id']] != null)
                      (data: entry, book: byId[entry['id']]!),
                ];
                if (items.isEmpty) {
                  return const QuietState(
                    icon: Icons.favorite_border,
                    title: 'Nothing saved yet',
                    body: 'Tap ♡ on any book. Staff sometimes send discounts only to readers who saved a book.',
                  );
                }
                final offers = items
                    .where((i) => i.book.onSale && i.book.wishlistOnly)
                    .toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    if (offers.isNotEmpty)
                      Entrance(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xfffbeedb),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.favorite,
                                color: heart,
                                size: 30,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  '${offers.length} wishlist-only offer${offers.length == 1 ? '' : 's'} for you · only readers who saved these books see these prices',
                                  style: BrandType.body(
                                    size: 13.5,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    for (final (index, item) in items.indexed)
                      Entrance.stagger(
                        index,
                        child: _WishRow(
                          store: widget.store,
                          book: item.book,
                          data: item.data,
                          open: () => widget.openBook(item.book),
                          add: () => addToPrintCart(
                            context,
                            widget.store,
                            item.book,
                            widget.requireSignIn,
                          ),
                          remove: () => attempt(
                            context,
                            () => _shop.unsave(item.book.id),
                            done: 'Removed from your wishlist',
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

class _WishRow extends StatelessWidget {
  const _WishRow({
    required this.store,
    required this.book,
    required this.data,
    required this.open,
    required this.add,
    required this.remove,
  });

  final Store store;
  final Book book;
  final Data data;
  final VoidCallback open, add, remove;

  @override
  Widget build(BuildContext context) {
    final saved = (data['priceAtSave'] as num?)?.toInt() ?? 0;
    final now = book.priceFor(wished: true);
    final wanted = data['wanted'] == true;
    final soldOut = book.hasPrint && book.stock == 0;
    final (String? news, Color color) = soldOut
        ? (
            wanted
                ? 'Sold out · you’re on the reprint list'
                : 'Sold out · tap the book to ask for a reprint',
            muted,
          )
        : wanted
        ? ('Back in stock! ${book.stock} copies', green)
        : now != null && saved > 0 && now < saved
        ? ('Price dropped ${money(saved)} → ${money(now)}', green)
        : (null, muted);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SaleCover(
              store: store,
              book: book,
              width: 64,
              heart: false,
              sealSize: 36,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bookNames(book).main,
                    style: BrandType.display(size: 16),
                  ),
                  Text(
                    book.author,
                    style: BrandType.body(size: 12, color: muted),
                  ),
                  const SizedBox(height: 4),
                  BookPrice(book: book, size: 15),
                  if (news != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        news,
                        style: BrandType.body(
                          size: 12.5,
                          weight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (book.hasPrint && !soldOut)
                        FilledButton.tonal(
                          onPressed: add,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            backgroundColor: paleGreen,
                            foregroundColor: deepGreen,
                          ),
                          child: const Text('Add to bag'),
                        ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Remove from wishlist',
                        onPressed: remove,
                        icon: const Icon(Icons.favorite, color: heart),
                      ),
                    ],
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
