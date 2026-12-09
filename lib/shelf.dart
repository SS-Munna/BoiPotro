import 'dart:async';

import 'package:flutter/material.dart';

import 'brand.dart';
import 'shop.dart';
import 'store.dart';

final _banglaScript = RegExp(r'[ঀ-৿]');

/// Bangla-first: the Bangla name when there is one, then the other.
({String main, String? second}) bookNames(Book book) {
  final alias = book.alias.trim();
  if (alias.isNotEmpty &&
      alias != book.title &&
      _banglaScript.hasMatch(alias) &&
      !_banglaScript.hasMatch(book.title)) {
    return (main: alias, second: book.title);
  }
  return (
    main: book.title,
    second: alias.isEmpty || alias == book.title ? null : alias,
  );
}

/// The reader's wishlist, shared by every heart in the app.
class Wishes extends ChangeNotifier {
  Wishes(this.store, this.requireSignIn) {
    _auth = store.auth.authStateChanges().listen((_) => _listen());
    _listen();
  }

  final Store store;
  final Future<bool> Function() requireSignIn;
  late final Shop shop = Shop(store);
  late final StreamSubscription<Object?> _auth;
  StreamSubscription<Set<String>>? _ids;
  Set<String> ids = const {};

  void _listen() {
    _ids?.cancel();
    _ids = shop.wishlistIds().listen((value) {
      ids = value;
      notifyListeners();
    }, onError: (Object _) {});
  }

  bool contains(String id) => ids.contains(id);

  /// Saves or removes [book]; returns a message for a snackbar.
  Future<String?> toggle(Book book) async {
    if (!await requireSignIn()) return null;
    final saved = contains(book.id);
    ids = saved ? ({...ids}..remove(book.id)) : {...ids, book.id};
    notifyListeners();
    try {
      if (saved) {
        await shop.unsave(book.id);
        return 'Removed from your wishlist';
      }
      await shop.save(book);
      return book.onSale && book.wishlistOnly
          ? 'Saved · your wishlist price is now ${money(book.salePrice!)}'
          : 'Saved · we’ll tell you when the price drops';
    } catch (error) {
      _listen();
      return displayError(error);
    }
  }

  @override
  void dispose() {
    _auth.cancel();
    _ids?.cancel();
    super.dispose();
  }
}

class WishesScope extends InheritedNotifier<Wishes> {
  const WishesScope({super.key, required Wishes wishes, required super.child})
    : super(notifier: wishes);

  static Wishes? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WishesScope>()?.notifier;
}

Future<void> toggleWish(BuildContext context, Book book) async {
  final wishes = WishesScope.of(context);
  if (wishes == null) return;
  final message = await wishes.toggle(book);
  if (message != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Whether [book]'s sale applies to this reader.
bool saleShows(BuildContext context, Book book) =>
    book.onSale &&
    (!book.wishlistOnly ||
        (WishesScope.of(context)?.contains(book.id) ?? false));

/// The price this reader pays, honouring wishlist-only offers.
int? readerPrice(BuildContext context, Book book) =>
    book.priceFor(wished: WishesScope.of(context)?.contains(book.id) ?? false);

/// A cover with rounded corners, a soft shadow, the discount seal and an
/// optional wishlist heart.
class SaleCover extends StatelessWidget {
  const SaleCover({
    super.key,
    required this.store,
    required this.book,
    this.width = 112,
    this.heart = true,
    this.sealSize,
    this.delay = const Duration(milliseconds: 250),
  });

  final Store store;
  final Book book;
  final double width;
  final bool heart;
  final double? sealSize;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final wishes = WishesScope.of(context);
    final saved = wishes?.contains(book.id) ?? false;
    final showSale = saleShows(context, book);
    final teaser = book.onSale && book.wishlistOnly && !saved;
    final height = width * 1.5;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2e000000),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: BookCover(
                store: store,
                book: book,
                width: width,
                height: height,
              ),
            ),
          ),
          if (book.hasPrint && book.stock == 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(6),
                ),
                child: ColoredBox(
                  color: const Color(0xd9141414),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'SOLD OUT',
                      textAlign: TextAlign.center,
                      style: BrandType.label(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          if (showSale || teaser)
            Positioned(
              right: -(sealSize ?? width * .42) * .28,
              top: -(sealSize ?? width * .42) * .24,
              child: SaleSeal(
                percent: book.salePercent,
                kind: SaleKind.parse(book.saleKind),
                word: book.saleWord.isEmpty ? null : book.saleWord,
                size: sealSize ?? width * .42,
                delay: delay,
              ),
            ),
          if (heart && wishes != null)
            Positioned(
              right: 4,
              bottom: book.hasPrint && book.stock == 0 ? 26 : 4,
              child: SizedBox.square(
                dimension: 40,
                child: HeartButton(
                  saved: saved,
                  size: 18,
                  onPressed: () => toggleWish(context, book),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Price with the old price struck through when a sale applies.
class BookPrice extends StatelessWidget {
  const BookPrice({super.key, required this.book, this.size = 15});

  final Book book;
  final double size;

  @override
  Widget build(BuildContext context) {
    final price = readerPrice(context, book) ?? book.ebookPrice;
    if (price == null) return const SizedBox.shrink();
    final sale = saleShows(context, book);
    return PriceTag(
      price: money(price),
      was: sale ? money(book.printPrice!) : null,
      size: size,
    );
  }
}

/// A book on a shelf: cover, Bangla-first name, author and price.
class BookTile extends StatelessWidget {
  const BookTile({
    super.key,
    required this.store,
    required this.book,
    required this.open,
    this.width = 112,
    this.index = 0,
  });

  final Store store;
  final Book book;
  final VoidCallback open;
  final double width;
  final int index;

  @override
  Widget build(BuildContext context) {
    final names = bookNames(book);
    return Entrance.stagger(
      index,
      child: SizedBox(
        width: width,
        child: Pressable(
          onTap: open,
          label: '${book.title} by ${book.author}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SaleCover(
                store: store,
                book: book,
                width: width,
                delay: Duration(milliseconds: 300 + 80 * index.clamp(0, 6)),
              ),
              const SizedBox(height: 9),
              Text(
                names.main,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BrandType.display(size: 14, height: 1.3),
              ),
              Text(
                book.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: BrandType.body(size: 12, color: muted),
              ),
              const SizedBox(height: 2),
              BookPrice(book: book, size: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// A horizontal shelf of [BookTile]s under a Bangla-first heading.
class BookShelf extends StatelessWidget {
  const BookShelf({
    super.key,
    required this.store,
    required this.bangla,
    required this.english,
    required this.books,
    required this.open,
    this.seeAll,
    this.note,
  });

  final Store store;
  final String bangla, english;
  final String? note;
  final List<Book> books;
  final ValueChanged<Book> open;
  final VoidCallback? seeAll;

  @override
  Widget build(BuildContext context) {
    if (books.isEmpty) return const SizedBox.shrink();
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 28, 4, 0),
          child: BilingualHeading(
            bangla,
            english,
            trailing: seeAll == null
                ? null
                : TextButton(onPressed: seeAll, child: const Text('See all')),
          ),
        ),
        if (note != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Text(note!, style: BrandType.body(size: 12, color: muted)),
          ),
        SizedBox(
          height: 168 + 22 + 98 * scale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
            itemCount: books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 16),
            itemBuilder: (context, index) => BookTile(
              store: store,
              book: books[index],
              index: index,
              open: () => open(books[index]),
            ),
          ),
        ),
      ],
    );
  }
}

/// Five small stars, filled to [rating].
class Stars extends StatelessWidget {
  const Stars({super.key, required this.rating, this.size = 15});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i - .25
                ? Icons.star_rounded
                : rating >= i - .75
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            size: size,
            color: marigold,
          ),
      ],
    ),
  );
}

/// A soft empty, loading or error message with one action.
class QuietState extends StatelessWidget {
  const QuietState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? body, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    // Scrolls rather than overflowing on short screens or at large text.
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(28),
      child: Entrance(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: paleGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: green, size: 28),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: BrandType.display(size: 18),
            ),
            if (body != null) ...[
              const SizedBox(height: 6),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: BrandType.body(size: 14, color: muted, height: 1.45),
              ),
            ],
            if (action != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    ),
  );
}

/// A one-line loading strip used at the top of lists.
class LoadingStrip extends StatelessWidget {
  const LoadingStrip({super.key});

  @override
  Widget build(BuildContext context) =>
      const LinearProgressIndicator(minHeight: 2);
}

String firstLetter(String name) {
  final trimmed = name.trim();
  return trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase();
}

/// Round initial avatar for readers.
class ReaderAvatar extends StatelessWidget {
  const ReaderAvatar(this.name, {super.key, this.size = 36});

  final String name;
  final double size;

  static const _tones = [
    Color(0xffe4f1ec),
    Color(0xfffbeedb),
    Color(0xfffde4e6),
    Color(0xffe8ecf7),
  ];

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _tones[name.hashCode.abs() % _tones.length],
        shape: BoxShape.circle,
      ),
      child: Text(
        firstLetter(name),
        style: BrandType.display(size: size * .42, color: deepGreen),
      ),
    ),
  );
}

/// Formats a date as `16 Dec`.
String shortDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]}';
}

/// Whole days from now until [date], at least 0.
int daysLeft(DateTime date) =>
    (date.difference(DateTime.now()).inHours / 24).ceil().clamp(0, 9999);

/// Sale line for a book, e.g. "16% off until 16 Dec".
String saleLine(Book book) =>
    '${book.salePercent}% off until ${shortDate(book.saleEnds!)}';

/// Convenience for screens that need the shop.
extension ShopAccess on Store {
  Shop get shop => Shop(this);
}

/// Shows a snackbar.
void say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Runs [action], showing its error (or [done]) in a snackbar.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action, {
  String? done,
}) async {
  try {
    await action();
    if (done != null && context.mounted) say(context, done);
    return true;
  } catch (error) {
    if (context.mounted) say(context, displayError(error));
    return false;
  }
}

/// The reader's names for a book condition.
const conditions = {
  'like-new': 'Like new',
  'good': 'Good',
  'worn': 'Well read',
};

/// Short label for a resale percentage.
String prelovedNote(Book book) => book.printPrice == null
    ? ''
    : 'Pre-loved from ${money(percentOf(book.printPrice!, resaleShare))}';

/// Background, accent and text colours for a campaign banner or poster.
(Color, Color, Color) campaignTone(String? tone) => switch (tone) {
  'green' => (green, marigold, Colors.white),
  'marigold' => (marigold, charcoal, ink),
  _ => (charcoal, marigold, Colors.white),
};
