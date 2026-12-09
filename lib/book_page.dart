import 'package:flutter/material.dart';

import 'adda.dart';
import 'authors.dart';
import 'brand.dart';
import 'commerce.dart';
import 'discovery.dart';
import 'editions.dart';
import 'reviews.dart';
import 'shelf.dart';
import 'shop.dart';
import 'store.dart';

enum _Edition { fresh, preloved, ebook }

class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({
    super.key,
    required this.store,
    required this.book,
    required this.requireSignIn,
    required this.openBook,
  });

  final Store store;
  final Book book;
  final Future<bool> Function() requireSignIn;
  final ValueChanged<Book> openBook;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  late final _books = widget.store.books();
  late final _shop = Shop(widget.store);
  late final _copies = _shop.preloved(widget.book.id);
  late final _reviews = _shop.reviewList(widget.book.id);
  late final _posts = _shop.posts();
  late final _demand = _shop.demand(widget.book.id);
  late Stream<bool> _wants = _shop.wants(widget.book.id);
  _Edition? _edition;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openCart() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => PrintCartScreen(
        store: widget.store,
        requireSignIn: widget.requireSignIn,
      ),
    ),
  );

  Future<void> _want(Book book, bool want) async {
    if (!await widget.requireSignIn() || !mounted) return;
    final ok = await attempt(
      context,
      () => _shop.setWant(book, want),
      done: want
          ? 'You’re on the list. We’ll tell you when it’s back.'
          : 'You left the list.',
    );
    if (ok && mounted) setState(() => _wants = _shop.wants(book.id));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Book>>(
    stream: _books,
    builder: (context, snapshot) {
      final catalogue = snapshot.data;
      final book = catalogue == null
          ? widget.book
          : catalogue.where((item) => item.id == widget.book.id).firstOrNull;
      return StreamBuilder<List<PrelovedCopy>>(
        stream: _copies,
        builder: (context, copiesSnapshot) {
          final copies = [...?copiesSnapshot.data]
            ..sort((a, b) => a.price.compareTo(b.price));
          return Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              // Clear over the cover backdrop, white once the page scrolls.
              backgroundColor: WidgetStateColor.resolveWith(
                (states) => states.contains(WidgetState.scrolledUnder)
                    ? paper
                    : paper.withValues(alpha: 0),
              ),
              foregroundColor: ink,
              title: const Text('Book'),
              actions: [
                if (book != null)
                  HeartButton(
                    saved: WishesScope.of(context)?.contains(book.id) ?? false,
                    filledBackground: false,
                    onPressed: () => toggleWish(context, book),
                  ),
                IconButton(
                  tooltip: 'Bag',
                  onPressed: _openCart,
                  icon: const Icon(Icons.shopping_bag_outlined),
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: snapshot.hasError
                ? QuietState(
                    icon: Icons.cloud_off_outlined,
                    title: 'Couldn’t open this book',
                    body: displayError(snapshot.error!),
                  )
                : book == null
                ? const QuietState(
                    icon: Icons.menu_book_outlined,
                    title: 'This book is no longer in the shop',
                  )
                : _body(context, book, copies, catalogue),
            bottomNavigationBar: book == null
                ? null
                : _actionBar(context, book, copies),
          );
        },
      );
    },
  );

  _Edition _chosen(Book book, List<PrelovedCopy> copies) {
    final options = [
      if (book.hasPrint && book.stock > 0) _Edition.fresh,
      if (copies.isNotEmpty) _Edition.preloved,
      if (book.hasEbook) _Edition.ebook,
    ];
    if (_edition != null && options.contains(_edition)) return _edition!;
    return options.firstOrNull ??
        (book.hasPrint ? _Edition.fresh : _Edition.ebook);
  }

  Widget _body(
    BuildContext context,
    Book book,
    List<PrelovedCopy> copies,
    List<Book>? catalogue,
  ) {
    final names = bookNames(book);
    final soldOut = book.hasPrint && book.stock == 0;
    final edition = _chosen(book, copies);
    final related = [
      ...?catalogue?.where(
        (other) =>
            other.id != book.id && other.genres.any(book.genres.contains),
      ),
    ].take(8).toList();
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        _Hero(store: widget.store, book: book),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Entrance(
            delay: const Duration(milliseconds: 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  names.main,
                  style: BrandType.display(size: 28, height: 1.25),
                ),
                if (names.second != null)
                  Text(
                    names.second!,
                    style: BrandType.body(
                      size: 16,
                      color: muted,
                      weight: FontWeight.w500,
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    AuthorAvatar(
                      book.author,
                      initial: book.authorAlias.isEmpty
                          ? null
                          : book.authorAlias,
                      size: 30,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        book.author,
                        style: BrandType.body(
                          size: 15,
                          color: deepGreen,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _RatingLine(reviews: _reviews, open: () => _openReviews(book)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tag in [
                      book.language == 'Bangla' ? 'বাংলা' : 'English',
                      ...book.genres.take(3),
                    ])
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: card,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(tag, style: BrandType.body(size: 13)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (saleShows(context, book))
          _SaleNote(book: book)
        else if (book.onSale && book.wishlistOnly)
          _WishlistTeaser(book: book, save: () => toggleWish(context, book)),
        if (soldOut)
          _DemandCard(
            book: book,
            demand: _demand,
            wants: _wants,
            busy: _busy,
            change: (want) => _run(() => _want(book, want)),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(
            children: [
              if (book.hasPrint && !soldOut)
                _EditionCard(
                  selected: edition == _Edition.fresh,
                  title: 'নতুন · New',
                  price: readerPrice(context, book)!,
                  was: saleShows(context, book) ? book.printPrice : null,
                  note: '${book.stock} in stock · delivered in 2–4 days',
                  select: () => setState(() => _edition = _Edition.fresh),
                ),
              if (copies.isNotEmpty)
                _EditionCard(
                  selected: edition == _Edition.preloved,
                  title: 'পুরোনো · Pre-loved',
                  price: copies.first.price,
                  note:
                      '${conditionLabel(copies.first.condition)} · checked by our staff · ${copies.length} left',
                  select: () => setState(() => _edition = _Edition.preloved),
                ),
              if (book.hasEbook)
                _EditionCard(
                  selected: edition == _Edition.ebook,
                  title: 'ই-বুক · E-book',
                  price: book.ebookPrice!,
                  note: 'Read in a minute, in My Library',
                  select: () => setState(() => _edition = _Edition.ebook),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            WishesScope.of(context)?.contains(book.id) ?? false
                ? '♥ Saved · you get wishlist-only offers and a note if the price drops'
                : 'Tap ♡ to save it for later and get wishlist-only offers',
            style: BrandType.body(size: 12, color: muted),
          ),
        ),
        _Section(
          bangla: 'বই সম্পর্কে',
          english: 'About the book',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                book.description.isEmpty
                    ? 'The publisher has yet to add a description.'
                    : book.description,
                style: BrandType.body(size: 16, height: 1.6),
              ),
              const SizedBox(height: 14),
              _Facts(book: book),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () =>
                    showReadingAssistant(context, widget.store, book),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: const Text('Ask the reading assistant'),
              ),
            ],
          ),
        ),
        if (book.authorBio.isNotEmpty)
          _Section(
            bangla: 'লেখক',
            english: 'About the author',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AuthorAvatar(
                      book.author,
                      initial: book.authorAlias.isEmpty
                          ? null
                          : book.authorAlias,
                      size: 64,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(book.author, style: BrandType.display(size: 18)),
                          if (book.authorAlias.isNotEmpty)
                            Text(
                              book.authorAlias,
                              style: BrandType.body(size: 14, color: muted),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  book.authorBio,
                  style: BrandType.body(size: 15, height: 1.55),
                ),
              ],
            ),
          ),
        if (book.hasPrint)
          _BuybackNote(
            book: book,
            store: widget.store,
            requireSignIn: widget.requireSignIn,
          ),
        _ReviewsPreview(reviews: _reviews, open: () => _openReviews(book)),
        _AddaPreview(
          posts: _posts,
          book: book,
          openAll: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => AddaScreen(
                store: widget.store,
                requireSignIn: widget.requireSignIn,
                openBook: widget.openBook,
                standalone: true,
                book: book,
              ),
            ),
          ),
          write: () async {
            if (!await widget.requireSignIn() || !context.mounted) return;
            await Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => NewPostScreen(store: widget.store, book: book),
              ),
            );
          },
        ),
        BookShelf(
          store: widget.store,
          bangla: 'আরও পড়ুন',
          english: 'Readers also bought',
          books: related,
          open: widget.openBook,
        ),
        const SizedBox(height: 28),
      ],
    );
  }

  void _openReviews(Book book) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ReviewsScreen(
        store: widget.store,
        book: book,
        requireSignIn: widget.requireSignIn,
      ),
    ),
  );

  Widget? _actionBar(
    BuildContext context,
    Book book,
    List<PrelovedCopy> copies,
  ) {
    final soldOut = book.hasPrint && book.stock == 0;
    final edition = _chosen(book, copies);
    if (!book.hasPrint && !book.hasEbook) return null;
    late final int price;
    late final String label;
    late final IconData icon;
    VoidCallback? action;
    switch (edition) {
      case _Edition.fresh:
        price = readerPrice(context, book) ?? 0;
        label = soldOut ? 'Sold out' : 'ব্যাগে নিন · Add to bag';
        icon = Icons.shopping_bag_outlined;
        if (!soldOut) {
          action = () => _run(
            () => addToPrintCart(
              context,
              widget.store,
              book,
              widget.requireSignIn,
            ),
          );
        }
      case _Edition.preloved:
        price = copies.first.price;
        label = 'Buy pre-loved';
        icon = Icons.recycling;
        action = () => _run(
          () => buyPrelovedCopy(
            context,
            widget.store,
            copies.first,
            widget.requireSignIn,
          ),
        );
      case _Edition.ebook:
        price = book.ebookPrice ?? 0;
        final ready =
            !widget.store.onlineDemo || book.digitalVersion.isNotEmpty;
        label = ready ? 'Get the e-book' : 'E-book coming soon';
        icon = Icons.auto_stories_outlined;
        if (ready) {
          action = () => _run(
            () => showEbookCheckout(
              context,
              widget.store,
              book,
              widget.requireSignIn,
            ),
          );
        }
    }
    final was = edition == _Edition.fresh && saleShows(context, book)
        ? book.printPrice
        : null;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: paper,
        border: Border(top: BorderSide(color: line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
          child: Row(
            children: [
              Flexible(
                child: PriceTag(
                  price: money(price),
                  was: was == null ? null : money(was),
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: _busy ? null : action,
                  icon: Icon(icon),
                  label: Text(label, textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.store, required this.book});

  final Store store;
  final Book book;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + kToolbarHeight;
    return SizedBox(
      height: top + 262,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              // The shop's own backdrop: pale green fading into the page,
              // with the ব-spine mark as a quiet watermark.
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [paleGreen, paper],
                      stops: [.35, 1],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: -wide * .12,
                top: top - 24,
                child: Opacity(
                  opacity: .07,
                  child: SpineMark(height: 250, color: deepGreen, ribbon: null),
                ),
              ),
              Positioned(
                left: -40,
                bottom: 30,
                child: Opacity(
                  opacity: .5,
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: marigold, width: 1.2),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: top + 8,
                left: 0,
                right: 0,
                child: Center(
                  child: Hero(
                    tag: 'cover-${book.id}',
                    child: Entrance(
                      offset: 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 28,
                              offset: Offset(0, 14),
                            ),
                          ],
                        ),
                        child: SaleCover(
                          store: store,
                          book: book,
                          width: 150,
                          heart: false,
                          sealSize: 66,
                          delay: const Duration(milliseconds: 520),
                        ),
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
}

class _RatingLine extends StatelessWidget {
  const _RatingLine({required this.reviews, required this.open});

  final Stream<List<Review>> reviews;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Review>>(
    stream: reviews,
    builder: (context, snapshot) {
      final list = snapshot.data ?? const <Review>[];
      final average = list.isEmpty
          ? 0.0
          : list.fold(0, (sum, r) => sum + r.rating) / list.length;
      return InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stars(rating: average, size: 17),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  list.isEmpty
                      ? 'No reviews yet · be the first buyer to rate it'
                      : '${average.toStringAsFixed(1)} · ${list.length} review${list.length == 1 ? '' : 's'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: BrandType.body(size: 13, weight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.chevron_right, size: 18, color: muted),
            ],
          ),
        ),
      );
    },
  );
}

class _SaleNote extends StatelessWidget {
  const _SaleNote({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final kind = SaleKind.parse(book.saleKind);
    final (color, text) = switch (kind) {
      SaleKind.special => (
        ink,
        '${book.saleWord.isEmpty ? 'বিশেষ' : book.saleWord} special · ${saleLine(book)}',
      ),
      SaleKind.wishlist => (
        const Color(0xff8a5a12),
        '♥ Your wishlist offer · ${saleLine(book)}',
      ),
      SaleKind.regular => (saleRed, 'Sale · ${saleLine(book)}'),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Entrance(
        delay: const Duration(milliseconds: 220),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: .25)),
          ),
          child: Row(
            children: [
              Icon(Icons.local_offer, color: color, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$text · save ${money(book.printPrice! - book.salePrice!)}',
                  style: BrandType.body(
                    size: 13.5,
                    weight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WishlistTeaser extends StatelessWidget {
  const _WishlistTeaser({required this.book, required this.save});
  final Book book;
  final VoidCallback save;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
    child: Material(
      color: const Color(0xfffbeedb),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: save,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.favorite, color: heart, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Wishlist offer: save this book and pay ${money(book.salePrice!)} instead of ${money(book.printPrice!)}.',
                  style: BrandType.body(size: 13.5, weight: FontWeight.w600),
                ),
              ),
              Text(
                'Save',
                style: BrandType.body(
                  size: 14,
                  weight: FontWeight.w700,
                  color: green,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DemandCard extends StatelessWidget {
  const _DemandCard({
    required this.book,
    required this.demand,
    required this.wants,
    required this.busy,
    required this.change,
  });

  final Book book;
  final Stream<Data?> demand;
  final Stream<bool> wants;
  final bool busy;
  final ValueChanged<bool> change;

  @override
  Widget build(BuildContext context) => StreamBuilder<Data?>(
    stream: demand,
    builder: (context, demandSnapshot) => StreamBuilder<bool>(
      stream: wants,
      initialData: false,
      builder: (context, wantSnapshot) {
        final count = (demandSnapshot.data?['count'] as num?)?.toInt() ?? 0;
        final wanted = wantSnapshot.data ?? false;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Entrance(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BilingualHeading('এখন স্টকে নেই', 'Out of stock', size: 18),
                  const SizedBox(height: 4),
                  Text(
                    'Tell us you want it. The more readers ask, the sooner we bring it back.',
                    style: BrandType.body(size: 13.5, color: muted),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: (count / restockTarget).clamp(0, 1),
                            ),
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, _) =>
                                LinearProgressIndicator(
                                  value: value,
                                  minHeight: 8,
                                  backgroundColor: paperDeep,
                                ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$count of $restockTarget',
                        style: BrandType.body(
                          size: 13,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: wanted
                          ? OutlinedButton.icon(
                              key: const ValueKey('wanted'),
                              onPressed: busy ? null : () => change(false),
                              icon: const Icon(Icons.check, color: green),
                              label: const Text(
                                'আপনি তালিকায় আছেন · You’re on the list',
                              ),
                            )
                          : FilledButton.icon(
                              key: const ValueKey('want'),
                              onPressed: busy ? null : () => change(true),
                              icon: const Icon(Icons.front_hand_outlined),
                              label: const Text('আমি চাই · I want this'),
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    wanted
                        ? 'It’s on your wishlist. We’ll show it there the moment it’s back.'
                        : 'Free. No payment until it is back and you decide to buy.',
                    style: BrandType.body(size: 12, color: muted),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _EditionCard extends StatelessWidget {
  const _EditionCard({
    required this.selected,
    required this.title,
    required this.price,
    required this.note,
    required this.select,
    this.was,
  });

  final bool selected;
  final String title, note;
  final int price;
  final int? was;
  final VoidCallback select;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      selected: selected,
      button: true,
      label: '$title, ${money(price)}',
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: selected ? paleGreen : paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? green : line,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: select,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? green : const Color(0xffb5b5b0),
                        width: selected ? 6 : 1.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ExcludeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: BrandType.body(
                              size: 15,
                              weight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            note,
                            style: BrandType.body(size: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(money(price), style: BrandType.display(size: 18)),
                        if (was != null)
                          Text(
                            money(was!),
                            style: BrandType.body(
                              size: 12,
                              color: const Color(0xff8a8a8a),
                            ).copyWith(decoration: TextDecoration.lineThrough),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.bangla,
    required this.english,
    required this.child,
    this.trailing,
  });

  final String bangla, english;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BilingualHeading(bangla, english, trailing: trailing),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class _Facts extends StatelessWidget {
  const _Facts({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final facts = [
      ('Language', book.language == 'Bangla' ? 'বাংলা' : 'English'),
      if (book.hasPrint) ('Delivery', '৳60 anywhere'),
      ('Pay with', 'Cash, bKash or SSLCommerz'),
    ];
    final edition = editionOf(book);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line),
      ),
      child: Column(
        children: [
          if (edition != null) ...[
            _PublisherRow(edition),
            const Divider(height: 1),
          ],
          for (final (index, fact) in facts.indexed) ...[
            if (index > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      fact.$1,
                      style: BrandType.body(size: 13, color: muted),
                    ),
                  ),
                  Text(
                    fact.$2,
                    style: BrandType.body(size: 13, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Publisher" with the publisher's logo, for the edition the cover shows.
class _PublisherRow extends StatelessWidget {
  const _PublisherRow(this.edition);
  final Edition edition;

  @override
  Widget build(BuildContext context) {
    final logo = edition.house
        ? const SpineMark(height: 22)
        : edition.logo == null
        ? null
        : Image.asset(
            edition.logo!,
            height: 26,
            fit: BoxFit.contain,
            cacheHeight: (26 * MediaQuery.devicePixelRatioOf(context)).ceil(),
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Text('Publisher', style: BrandType.body(size: 13, color: muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (logo != null) ...[
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 66),
                    child: logo,
                  ),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    edition.year == null
                        ? edition.publisher
                        : '${edition.publisher} · ${edition.year}',
                    textAlign: TextAlign.end,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: BrandType.body(size: 13, weight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BuybackNote extends StatelessWidget {
  const _BuybackNote({
    required this.book,
    required this.store,
    required this.requireSignIn,
  });

  final Book book;
  final Store store;
  final Future<bool> Function() requireSignIn;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
    child: Material(
      color: paleGreen,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => SellBackScreen(
              store: store,
              book: book,
              requireSignIn: requireSignIn,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.recycling, color: deepGreen),
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    style: BrandType.body(size: 13.5, color: deepGreen),
                    children: [
                      const TextSpan(
                        text: 'Buy it new, and when you’re done Boi Potro buys it back for ',
                      ),
                      TextSpan(
                        text: money(percentOf(book.printPrice!, buybackShare)),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(text: ' in store credit or bKash (demo).'),
                    ],
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, color: deepGreen),
            ],
          ),
        ),
      ),
    ),
  );
}

class _ReviewsPreview extends StatelessWidget {
  const _ReviewsPreview({required this.reviews, required this.open});

  final Stream<List<Review>> reviews;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Review>>(
    stream: reviews,
    builder: (context, snapshot) {
      final list = [...?snapshot.data]
        ..sort((a, b) => b.helpful.compareTo(a.helpful));
      return _Section(
        bangla: 'রিভিউ',
        english: 'Ratings and reviews',
        trailing: TextButton(
          onPressed: open,
          child: Text(list.isEmpty ? 'Write one' : 'See all'),
        ),
        child: list.isEmpty
            ? Text(
                'Only readers who bought this book can rate it.',
                style: BrandType.body(size: 13, color: muted),
              )
            : Column(
                children: [
                  for (final review in list.take(2))
                    ReviewCard(review: review, compact: true),
                ],
              ),
      );
    },
  );
}

class _AddaPreview extends StatelessWidget {
  const _AddaPreview({
    required this.posts,
    required this.book,
    required this.openAll,
    required this.write,
  });

  final Stream<List<Post>> posts;
  final Book book;
  final VoidCallback openAll, write;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Post>>(
    stream: posts,
    builder: (context, snapshot) {
      if (!snapshot.hasData) return const SizedBox.shrink();
      final mine = [...snapshot.data!.where((post) => post.bookId == book.id)];
      if (mine.isEmpty) {
        return _Section(
          bangla: 'আড্ডায়',
          english: 'What readers say',
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'No one has talked about this book yet.',
                  style: BrandType.body(size: 13.5, color: muted),
                ),
              ),
              TextButton.icon(
                onPressed: write,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Start the আড্ডা'),
              ),
            ],
          ),
        );
      }
      return _Section(
        bangla: 'আড্ডায়',
        english: 'What readers say',
        trailing: TextButton(
          onPressed: openAll,
          child: Text('All ${mine.length}'),
        ),
        child: Column(
          children: [
            for (final post in mine.take(2))
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ReaderAvatar(post.name, size: 32),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          style: BrandType.body(size: 13.5, height: 1.45),
                          children: [
                            TextSpan(
                              text: post.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: post.kind == 'sale'
                                  ? ' · selling a used copy · ${money(post.price ?? 0)}\n'
                                  : '\n',
                              style: const TextStyle(color: muted),
                            ),
                            TextSpan(
                              text: post.kind == 'spoiler'
                                  ? 'Spoiler hidden · open আড্ডা to read it'
                                  : post.text,
                            ),
                          ],
                        ),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
