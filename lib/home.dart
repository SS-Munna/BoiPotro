import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'adda.dart';
import 'authors.dart';
import 'brand.dart';
import 'catalogue.dart';
import 'shelf.dart';
import 'shop.dart';
import 'store.dart';

/// The Bangla greeting for an hour of the day (0–23), using the parts of
/// the day people in Bangladesh actually say: morning, midday, afternoon,
/// evening and night.
String greetingFor(int hour) => switch (hour) {
  >= 5 && < 12 => 'সুপ্রভাত',
  >= 12 && < 15 => 'শুভ দুপুর',
  >= 15 && < 17 => 'শুভ বিকেল',
  >= 17 && < 21 => 'শুভ সন্ধ্যা',
  _ => 'শুভ রাত্রি',
};

/// The first hour of each greeting band, in order.
const _greetingStarts = [5, 12, 15, 17, 21];

/// The home greeting. It follows the clock: it changes on its own when the
/// part of the day changes and checks again whenever the app comes back.
class Greeting extends StatefulWidget {
  const Greeting({super.key, required this.name});

  final String name;

  @override
  State<Greeting> createState() => _GreetingState();
}

class _GreetingState extends State<Greeting> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _tick);
    _schedule();
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    _schedule();
  }

  /// Wakes up at the start of the next greeting band.
  void _schedule() {
    _timer?.cancel();
    final now = DateTime.now();
    final next = _greetingStarts
        .map((h) => DateTime(now.year, now.month, now.day, h))
        .firstWhere(
          (t) => t.isAfter(now),
          orElse: () =>
              DateTime(now.year, now.month, now.day + 1, _greetingStarts.first),
        );
    _timer = Timer(next.difference(now) + const Duration(seconds: 1), _tick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hello = greetingFor(DateTime.now().hour);
    return Text(
      widget.name.isEmpty ? '$hello!' : '$hello, ${widget.name}',
      style: BrandType.display(size: 22),
    );
  }
}

/// Home: a big sale banner, a slim continue-reading row, this week's pick,
/// shelves, আড্ডা and the pre-loved corner.
class HomeFeed extends StatefulWidget {
  const HomeFeed({
    super.key,
    required this.store,
    required this.openBook,
    required this.openCatalogue,
    required this.openLibrary,
    required this.openAdda,
    required this.openDiscovery,
    required this.requireSignIn,
  });

  final Store store;
  final ValueChanged<Book> openBook;
  final void Function({String? genre, String? query}) openCatalogue;
  final VoidCallback openLibrary, openAdda, openDiscovery;
  final Future<bool> Function() requireSignIn;

  @override
  State<HomeFeed> createState() => _HomeFeedState();
}

class _HomeFeedState extends State<HomeFeed> {
  late final _shop = Shop(widget.store);
  late Stream<List<Book>> _books = widget.store.books();
  late final _categories = widget.store.categories();
  late final _home = _shop.home();
  late final _posts = _shop.posts();
  late final _preloved = _shop.prelovedShelf();
  late Future<List<Campaign>> _campaigns = _shop.liveCampaigns();

  Future<void> _refresh() async {
    setState(() {
      _books = widget.store.books();
      _campaigns = _shop.liveCampaigns();
    });
    await _books.first;
  }

  void _openSale(List<Book> books) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => SaleScreen(
        store: widget.store,
        books: books,
        openBook: widget.openBook,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Book>>(
    stream: _books,
    builder: (context, snapshot) {
      final books = snapshot.data ?? const <Book>[];
      final wishes = WishesScope.of(context);
      final onSale =
          books
              .where(
                (b) =>
                    b.onSale &&
                    (!b.wishlistOnly || (wishes?.contains(b.id) ?? false)),
              )
              .toList()
            ..sort((a, b) => b.salePercent.compareTo(a.salePercent));
      final popular = books.where((b) => b.popular).take(5).toList();
      final user = widget.store.auth.currentUser;
      final name = (user?.displayName ?? '').trim().split(' ').first;
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 28),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Entrance(child: Greeting(name: name)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Material(
                color: card,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => widget.openCatalogue(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search, color: muted),
                        const SizedBox(width: 10),
                        Text(
                          'বই বা লেখক খুঁজুন · Search books or authors',
                          style: BrandType.body(size: 14, color: muted),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            FutureBuilder<List<Campaign>>(
              future: _campaigns,
              builder: (context, campaigns) {
                final campaign = campaigns.data?.firstOrNull;
                if (onSale.isEmpty && campaign == null) {
                  return const SizedBox.shrink();
                }
                return SaleBanner(
                  store: widget.store,
                  campaign: campaign,
                  books: onSale,
                  open: () => _openSale(onSale),
                );
              },
            ),
            ContinueReading(store: widget.store, open: widget.openLibrary),
            StreamBuilder<List<String>>(
              stream: _categories,
              builder: (context, categories) {
                final list = categories.data ?? const <String>[];
                if (list.isEmpty) return const SizedBox(height: 4);
                return SizedBox(
                  height: 56,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    children: [
                      for (final (index, genre) in list.indexed)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Entrance.stagger(
                            index,
                            child: ActionChip(
                              label: Text(genre),
                              onPressed: () =>
                                  widget.openCatalogue(genre: genre),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            if (snapshot.hasError)
              QuietState(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn’t load the shop',
                body: displayError(snapshot.error!),
                action: 'Try again',
                onAction: _refresh,
              ),
            if (!snapshot.hasData && !snapshot.hasError)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (snapshot.hasData) ...[
              StreamBuilder<Data>(
                stream: _home,
                builder: (context, home) {
                  final id = home.data?['weekPickId'] as String? ?? '';
                  final pick =
                      books.where((b) => b.id == id).firstOrNull ??
                      books.where((b) => b.featured).firstOrNull ??
                      books.firstOrNull;
                  if (pick == null) return const SizedBox.shrink();
                  return WeekPick(
                    store: widget.store,
                    book: pick,
                    note: home.data?['weekPickNote'] as String? ?? '',
                    open: () => widget.openBook(pick),
                  );
                },
              ),
              BookShelf(
                store: widget.store,
                bangla: 'ছাড়ে বই',
                english: 'On sale',
                books: onSale.take(10).toList(),
                open: widget.openBook,
                seeAll: onSale.length > 3 ? () => _openSale(onSale) : null,
              ),
              BookShelf(
                store: widget.store,
                bangla: 'নতুন বই',
                english: 'New arrivals',
                books: books.take(10).toList(),
                open: widget.openBook,
                seeAll: () => widget.openCatalogue(),
              ),
              if (popular.isNotEmpty)
                _MostRead(
                  store: widget.store,
                  books: popular,
                  open: widget.openBook,
                ),
              _AddaTeaser(
                store: widget.store,
                posts: _posts,
                requireSignIn: widget.requireSignIn,
                open: widget.openAdda,
                openBook: widget.openBook,
              ),
              StreamBuilder<List<PrelovedCopy>>(
                stream: _preloved,
                builder: (context, copies) {
                  final byBook = {for (final b in books) b.id: b};
                  final list = [
                    for (final copy in copies.data ?? const <PrelovedCopy>[])
                      if (byBook[copy.bookId] != null)
                        (copy: copy, book: byBook[copy.bookId]!),
                  ];
                  if (list.isEmpty) return const SizedBox.shrink();
                  return _PrelovedShelf(
                    store: widget.store,
                    items: list,
                    open: widget.openBook,
                  );
                },
              ),
              _Authors(
                books: books,
                open: (author) => widget.openCatalogue(query: author),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                child: _AskLibrarian(open: widget.openDiscovery),
              ),
              const _Promises(),
            ],
          ],
        ),
      );
    },
  );
}

/// The big sale banner at the top of Home.
class SaleBanner extends StatelessWidget {
  const SaleBanner({
    super.key,
    required this.store,
    required this.books,
    required this.open,
    this.campaign,
  });

  final Store store;
  final List<Book> books;
  final Campaign? campaign;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final best = books.fold(0, (m, b) => math.max(m, b.salePercent));
    final ends = books
        .map((b) => b.saleEnds!)
        .fold<DateTime?>(null, (m, d) => m == null || d.isAfter(m) ? d : m);
    final tone = campaign?.tone;
    final (background, sun, text) = campaignTone(tone);
    final soft = text.withValues(alpha: .86);
    final covers = books.take(3).toList();
    final headline = campaign?.headline.isNotEmpty == true
        ? campaign!.headline
        : 'বাছাই করা বইয়ে ছাড়';
    final kicker = campaign?.kicker.isNotEmpty == true
        ? campaign!.kicker
        : 'সীমিত সময় · Limited time';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Entrance(
        child: Semantics(
          button: true,
          label:
              '$headline. ${best > 0 ? 'Up to $best% off.' : ''} ${ends == null ? '' : '${daysLeft(ends)} days left.'}',
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: open,
              child: SizedBox(
                height: 268,
                child: Stack(
                  children: [
                    Positioned(
                      right: -36,
                      top: 40,
                      child: Entrance(
                        delay: const Duration(milliseconds: 150),
                        offset: 40,
                        child: Container(
                          width: 200,
                          height: 200,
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
                    for (final (index, book)
                        in covers.indexed.toList().reversed)
                      Positioned(
                        right: const [8.0, 30.0, -6.0][index],
                        top: const [30.0, 46.0, 58.0][index],
                        child: _FanCover(
                          store: store,
                          book: book,
                          angle: [0.0, -.21, .17][index],
                          width: index == 0 ? 86 : 78,
                          delay: Duration(milliseconds: 420 - index * 80),
                          seal: index == 0,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 22, 132, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: text.withValues(alpha: .16),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Text(
                              kicker,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BrandType.body(
                                size: 12,
                                weight: FontWeight.w600,
                                color: text,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            headline,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: BrandType.display(
                              size: 24,
                              color: text,
                              height: 1.25,
                            ),
                          ),
                          if (best > 0)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      'up to ',
                                      style: BrandType.body(
                                        size: 13,
                                        color: soft,
                                      ),
                                    ),
                                  ),
                                  TweenAnimationBuilder<int>(
                                    tween: IntTween(begin: 0, end: best),
                                    duration: const Duration(milliseconds: 900),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, value, _) => Text(
                                      '$value%',
                                      style: BrandType.display(
                                        size: 56,
                                        weight: FontWeight.w800,
                                        color: text,
                                        height: 1.05,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: 8,
                                      left: 4,
                                    ),
                                    child: Text(
                                      'ছাড়',
                                      style: BrandType.body(
                                        size: 15,
                                        weight: FontWeight.w700,
                                        color: text,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else if (campaign?.body.isNotEmpty == true)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                campaign!.body,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: BrandType.body(size: 13, color: soft),
                              ),
                            ),
                          if (ends != null)
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: 'ends ${shortDate(ends)} · '),
                                  TextSpan(
                                    text: '${daysLeft(ends)} days left',
                                    style: TextStyle(
                                      color: text,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BrandType.body(size: 13, color: soft),
                            ),
                          const Spacer(),
                          Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            decoration: BoxDecoration(
                              color: tone == 'marigold' ? ink : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    campaign?.button ?? 'দেখুন · Shop now',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: BrandType.body(
                                      size: 14,
                                      weight: FontWeight.w700,
                                      color: tone == 'marigold'
                                          ? Colors.white
                                          : background,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.arrow_forward,
                                  size: 16,
                                  color: tone == 'marigold'
                                      ? Colors.white
                                      : background,
                                ),
                              ],
                            ),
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
}

class _FanCover extends StatefulWidget {
  const _FanCover({
    required this.store,
    required this.book,
    required this.angle,
    required this.width,
    required this.delay,
    this.seal = false,
  });

  final Store store;
  final Book book;
  final double angle, width;
  final Duration delay;
  final bool seal;

  @override
  State<_FanCover> createState() => _FanCoverState();
}

class _FanCoverState extends State<_FanCover>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Opacity(
          opacity: _controller.value,
          child: Transform.translate(
            offset: Offset(0, 30 * (1 - curve.value)),
            child: Transform.rotate(
              angle: widget.angle * curve.value,
              child: child,
            ),
          ),
        ),
        child: widget.seal
            ? SaleCover(
                store: widget.store,
                book: widget.book,
                width: widget.width,
                heart: false,
                sealSize: 50,
                delay: const Duration(milliseconds: 900),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x59000000),
                      blurRadius: 22,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: BookCover(
                    store: widget.store,
                    book: widget.book,
                    width: widget.width,
                    height: widget.width * 1.5,
                  ),
                ),
              ),
      ),
    );
  }
}

/// This week's pick, chosen by staff.
class WeekPick extends StatelessWidget {
  const WeekPick({
    super.key,
    required this.store,
    required this.book,
    required this.open,
    this.note = '',
  });

  final Store store;
  final Book book;
  final String note;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final names = bookNames(book);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: Entrance(
        delay: const Duration(milliseconds: 120),
        child: Pressable(
          onTap: open,
          label: 'This week’s pick: ${book.title}',
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Hero(
                  tag: 'cover-${book.id}',
                  child: SaleCover(store: store, book: book, width: 100),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'এই সপ্তাহের বই · THIS WEEK’S PICK',
                        style: BrandType.label(color: green),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        names.main,
                        style: BrandType.display(size: 21, height: 1.25),
                      ),
                      if (names.second != null)
                        Text(
                          names.second!,
                          style: BrandType.body(size: 14, color: muted),
                        ),
                      Text(
                        book.author,
                        style: BrandType.body(size: 13, color: muted),
                      ),
                      if (note.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          '“$note”',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: BrandType.body(
                            size: 13,
                            height: 1.45,
                          ).copyWith(fontStyle: FontStyle.italic),
                        ),
                      ],
                      const SizedBox(height: 10),
                      BookPrice(book: book, size: 18),
                      const SizedBox(height: 10),
                      FilledButton(
                        onPressed: open,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('View book'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MostRead extends StatelessWidget {
  const _MostRead({
    required this.store,
    required this.books,
    required this.open,
  });

  final Store store;
  final List<Book> books;
  final ValueChanged<Book> open;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 28, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BilingualHeading('সবচেয়ে বেশি পড়া', 'Most read'),
        Text(
          'From real orders on Boi Potro',
          style: BrandType.body(size: 12, color: muted),
        ),
        const SizedBox(height: 8),
        for (final (index, book) in books.indexed)
          Entrance.stagger(
            index,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => open(book),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(
                        '${index + 1}',
                        style: BrandType.display(size: 26, color: green),
                      ),
                    ),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: BookCover(
                        store: store,
                        book: book,
                        width: 40,
                        height: 60,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bookNames(book).main,
                            style: BrandType.display(size: 15),
                          ),
                          Text(
                            book.author,
                            style: BrandType.body(size: 12, color: muted),
                          ),
                          BookPrice(book: book, size: 13),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _AddaTeaser extends StatelessWidget {
  const _AddaTeaser({
    required this.store,
    required this.posts,
    required this.requireSignIn,
    required this.open,
    required this.openBook,
  });

  final Store store;
  final Stream<List<Post>> posts;
  final Future<bool> Function() requireSignIn;
  final VoidCallback open;
  final ValueChanged<Book> openBook;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Post>>(
    stream: posts,
    builder: (context, snapshot) {
      final post = snapshot.data?.where((p) => p.kind != 'spoiler').firstOrNull;
      if (post == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 28, 4, 0),
            child: BilingualHeading(
              'আড্ডা থেকে',
              'From readers',
              trailing: TextButton(onPressed: open, child: const Text('Open')),
            ),
          ),
          PostCard(
            key: ValueKey(post.id),
            store: store,
            post: post,
            requireSignIn: requireSignIn,
            openBook: openBook,
          ),
        ],
      );
    },
  );
}

class _PrelovedShelf extends StatelessWidget {
  const _PrelovedShelf({
    required this.store,
    required this.items,
    required this.open,
  });

  final Store store;
  final List<({PrelovedCopy copy, Book book})> items;
  final ValueChanged<Book> open;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 28, 16, 0),
        child: BilingualHeading('পুরোনো বই', 'Pre-loved'),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          'Checked by our staff · 40% off new',
          style: BrandType.body(size: 12, color: muted),
        ),
      ),
      SizedBox(
        height: 250 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            final item = items[index];
            return Entrance.stagger(
              index,
              child: SizedBox(
                width: 100,
                child: Pressable(
                  onTap: () => open(item.book),
                  label: 'Pre-loved ${item.book.title}',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: BookCover(
                              store: store,
                              book: item.book,
                              width: 100,
                              height: 150,
                            ),
                          ),
                          Positioned(
                            left: 6,
                            top: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: leaf,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Pre-loved',
                                style: BrandType.body(
                                  size: 10,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        bookNames(item.book).main,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BrandType.display(size: 13),
                      ),
                      PriceTag(
                        price: money(item.copy.price),
                        was: item.book.printPrice == null
                            ? null
                            : money(item.book.printPrice!),
                        size: 14,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

class _Authors extends StatelessWidget {
  const _Authors({required this.books, required this.open});
  final List<Book> books;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    final bangla = <String, String>{};
    for (final book in books) {
      counts[book.author] = (counts[book.author] ?? 0) + 1;
      if (book.authorAlias.isNotEmpty) bangla[book.author] = book.authorAlias;
    }
    final authors = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    if (authors.length < 2) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 28, 16, 0),
          child: BilingualHeading('লেখক', 'Shop by author'),
        ),
        SizedBox(
          height: 112,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            children: [
              for (final (index, author) in authors.take(10).indexed)
                Entrance.stagger(
                  index,
                  child: SizedBox(
                    width: 82,
                    child: Pressable(
                      onTap: () => open(author),
                      label: 'Books by $author',
                      child: Column(
                        children: [
                          AuthorAvatar(
                            author,
                            initial: bangla[author],
                            size: 58,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            author.split(' ').last,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BrandType.body(size: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AskLibrarian extends StatelessWidget {
  const _AskLibrarian({required this.open});
  final VoidCallback open;

  @override
  Widget build(BuildContext context) => Material(
    color: paleGreen,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.auto_awesome_outlined, color: deepGreen),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'কী পড়বেন? · Ask the librarian',
                    style: BrandType.display(size: 15, color: deepGreen),
                  ),
                  Text(
                    'Picks by mood, genre or language, with a reason for each.',
                    style: BrandType.body(size: 12, color: deepGreen),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward, color: deepGreen),
          ],
        ),
      ),
    ),
  );
}

class _Promises extends StatelessWidget {
  const _Promises();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
    child: Row(
      children: [
        for (final (icon, text) in const [
          (Icons.local_shipping_outlined, '৳60 delivery\nanywhere'),
          (Icons.payments_outlined, 'Cash, bKash or\nSSLCommerz'),
          (Icons.recycling, 'Sell it back\nafter reading'),
        ])
          Expanded(
            child: Column(
              children: [
                Icon(icon, color: green),
                const SizedBox(height: 4),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: BrandType.body(size: 11.5, color: muted, height: 1.3),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Every book on sale for this reader.
class SaleScreen extends StatelessWidget {
  const SaleScreen({
    super.key,
    required this.store,
    required this.books,
    required this.openBook,
  });

  final Store store;
  final List<Book> books;
  final ValueChanged<Book> openBook;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ছাড়ে বই · On sale')),
    body: books.isEmpty
        ? const QuietState(
            icon: Icons.local_offer_outlined,
            title: 'No sale right now',
            body: 'Save books to your wishlist to hear when they drop.',
          )
        : LayoutBuilder(
            builder: (context, constraints) {
              final columns = math.max(2, (constraints.maxWidth / 150).floor());
              final width =
                  (constraints.maxWidth - 32 - (columns - 1) * 16) / columns;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 28),
                child: Wrap(
                  spacing: 16,
                  runSpacing: 22,
                  children: [
                    for (final (index, book) in books.indexed)
                      BookTile(
                        store: store,
                        book: book,
                        width: width,
                        index: index,
                        open: () => openBook(book),
                      ),
                  ],
                ),
              );
            },
          ),
  );
}
