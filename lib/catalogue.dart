import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'brand.dart';

import 'store.dart';

enum _Format {
  all('All formats'),
  ebook('E-books'),
  print('Print');

  const _Format(this.label);
  final String label;

  bool includes(Book book) => switch (this) {
    all => true,
    ebook => book.hasEbook,
    print => book.hasPrint,
  };
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.openBook,
    required this.openCatalogue,
    required this.openDiscovery,
    this.openLibrary,
  });

  final Store store;
  final ValueChanged<Book> openBook;
  final VoidCallback openCatalogue, openDiscovery;
  final VoidCallback? openLibrary;

  @override
  Widget build(BuildContext context) => _Browse(
    store: store,
    openBook: openBook,
    openCatalogue: openCatalogue,
    openDiscovery: openDiscovery,
    openLibrary: openLibrary,
  );
}

class CatalogueScreen extends StatelessWidget {
  const CatalogueScreen({
    super.key,
    required this.store,
    required this.openBook,
    this.genre,
    this.query,
  });

  final Store store;
  final ValueChanged<Book> openBook;
  final String? genre, query;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Browse catalogue')),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: _Browse(
          store: store,
          openBook: openBook,
          initialGenre: genre,
          initialQuery: query,
        ),
      ),
    ),
  );
}

class _Browse extends StatefulWidget {
  const _Browse({
    required this.store,
    required this.openBook,
    this.openCatalogue,
    this.openDiscovery,
    this.openLibrary,
    this.initialGenre,
    this.initialQuery,
  });

  final Store store;
  final ValueChanged<Book> openBook;
  final VoidCallback? openCatalogue, openDiscovery, openLibrary;
  final String? initialGenre, initialQuery;

  bool get isHome => openCatalogue != null;

  @override
  State<_Browse> createState() => _BrowseState();
}

class _BrowseState extends State<_Browse> {
  late final _search = TextEditingController(text: widget.initialQuery);
  _Format _format = _Format.all;
  String? _language;
  late String? _genre = widget.initialGenre;
  late Stream<List<Book>> _books = widget.store.books();
  late final _genres = widget.store.categories();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Book>>(
    stream: _books,
    builder: (context, snapshot) {
      final books = snapshot.data ?? const <Book>[];
      final query = _search.text.trim();
      final selected = books
          .where(
            (book) =>
                _format.includes(book) &&
                (_language == null || book.language == _language) &&
                (_genre == null || book.genres.contains(_genre)) &&
                (query.isEmpty || book.matches(query)),
          )
          .toList();
      final home = widget.isHome && query.isEmpty && _format == _Format.all;
      final featured =
          books.where((book) => book.featured && book.hasPrint).firstOrNull ??
          (widget.store.onlineDemo
              ? books.where((book) => book.hasPrint).firstOrNull
              : null);
      final popular = books.where((book) => book.popular).take(5).toList();
      return ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search books or authors',
              prefixIcon: const Icon(Icons.search, color: muted, size: 21),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(_search.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final format in _Format.values)
                Semantics(
                  selected: _format == format,
                  button: true,
                  child: InkWell(
                    onTap: () => setState(() => _format = format),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              format.label,
                              style: BrandType.body(
                                size: 14,
                                weight: _format == format
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: _format == format ? ink : muted,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              height: 2,
                              width: _format == format ? 26 : 0,
                              color: green,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (!widget.isHome) ...[
            const SizedBox(height: 8),
            StreamBuilder<List<String>>(
              stream: _genres,
              builder: (context, genres) {
                final choices = <String>{...?genres.data, ?_genre};
                return Wrap(
                  spacing: 9,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _FilterMenu(
                      label: _language ?? 'All languages',
                      value: _language ?? '',
                      choices: const {
                        '': 'All languages',
                        'Bangla': 'Bangla',
                        'English': 'English',
                      },
                      change: (value) => setState(
                        () => _language = value.isEmpty ? null : value,
                      ),
                    ),
                    _FilterMenu(
                      label: _genre ?? 'All categories',
                      value: _genre ?? '',
                      choices: {
                        '': 'All categories',
                        for (final item in choices) item: item,
                      },
                      change: (value) =>
                          setState(() => _genre = value.isEmpty ? null : value),
                    ),
                  ],
                );
              },
            ),
          ],
          const SizedBox(height: 9),
          if (home && widget.openLibrary != null) ...[
            ContinueReading(store: widget.store, open: widget.openLibrary!),
          ],
          if (home && featured != null) ...[
            _Featured(
              book: featured,
              open: () => widget.openBook(featured),
              store: widget.store,
            ),
            const SizedBox(height: 13),
          ],
          if (home) _DiscoveryLink(open: widget.openDiscovery!),
          if (snapshot.hasError)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(displayError(snapshot.error!)),
                  TextButton(
                    onPressed: () =>
                        setState(() => _books = widget.store.books()),
                    child: const Text('Reload catalogue'),
                  ),
                ],
              ),
            ),
          if (!snapshot.hasError && !snapshot.hasData)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (snapshot.hasData) ...[
            const SizedBox(height: 11),
            _SectionHeading(
              title: home
                  ? 'New arrivals'
                  : query.isEmpty
                  ? 'Books'
                  : 'Search results',
              action: home ? widget.openCatalogue : null,
            ),
            if (selected.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  query.isEmpty
                      ? 'No books match these filters yet.'
                      : 'No books match “$query”.',
                  style: const TextStyle(color: muted),
                ),
              ),
            if (home && selected.isNotEmpty)
              _NewReleases(
                store: widget.store,
                books: selected.take(6).toList(),
                open: widget.openBook,
              ),
            if (!home)
              for (final book in selected)
                BookRow(
                  store: widget.store,
                  book: book,
                  open: () => widget.openBook(book),
                  preferredPrint: _format == _Format.print,
                ),
            if (home && popular.isNotEmpty) ...[
              const SizedBox(height: 24),
              const _SectionHeading(title: 'Popular books'),
              for (final book in popular)
                BookRow(
                  store: widget.store,
                  book: book,
                  open: () => widget.openBook(book),
                ),
            ],
          ],
        ],
      );
    },
  );
}

class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    required this.label,
    required this.value,
    required this.choices,
    required this.change,
  });

  final String label, value;
  final Map<String, String> choices;
  final ValueChanged<String> change;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    initialValue: value,
    onSelected: change,
    itemBuilder: (_) => [
      for (final item in choices.entries)
        PopupMenuItem(value: item.key, child: Text(item.value)),
    ],
    child: Chip(
      label: Text(label),
      avatar: const Icon(Icons.expand_more, size: 17),
    ),
  );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action});

  final String title;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: ink)),
    ),
    child: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: BrandType.display(size: 21)),
            ),
          ),
          if (action != null)
            TextButton(
              onPressed: action,
              child: const Text('The whole shelf →'),
            ),
        ],
      ),
    ),
  );
}

class _Featured extends StatelessWidget {
  const _Featured({
    required this.book,
    required this.open,
    required this.store,
  });
  final Book book;
  final VoidCallback open;
  final Store store;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth < 300 ||
          MediaQuery.textScalerOf(context).scale(16) > 24;
      final cover = _DisplayedCover(
        store: store,
        book: book,
        width: compact ? 96 : 118,
      );
      final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text("THIS WEEK'S PICK", style: BrandType.label(color: green)),
          const SizedBox(height: 6),
          Text(
            book.title,
            style: BrandType.display(
              size: 26,
              weight: FontWeight.w800,
              height: 1.02,
            ),
          ),
          if (book.alias.isNotEmpty)
            Text(book.alias, style: BrandType.bangla(size: 16, color: muted)),
          const SizedBox(height: 4),
          Text(book.author, style: BrandType.body(size: 13, color: muted)),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                money(book.printPrice ?? book.ebookPrice ?? 0),
                style: BrandType.display(size: 21),
              ),
              const Spacer(),
              ElevatedButton(onPressed: open, child: const Text('View book →')),
            ],
          ),
        ],
      );
      return Semantics(
        container: true,
        label: 'Featured book',
        child: Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: ink),
              bottom: BorderSide(color: ink),
            ),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [cover, const SizedBox(height: 14), text],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cover,
                    const SizedBox(width: 16),
                    Expanded(child: text),
                  ],
                ),
        ),
      );
    },
  );
}

class _DisplayedCover extends StatelessWidget {
  const _DisplayedCover({
    required this.store,
    required this.book,
    required this.width,
  });
  final Store store;
  final Book book;
  final double width;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      boxShadow: [BoxShadow(color: Color(0xffd9d0be), offset: Offset(4, 6))],
    ),
    child: BookCover(
      store: store,
      book: book,
      width: width,
      height: width * 1.5,
    ),
  );
}

class _NewReleases extends StatelessWidget {
  const _NewReleases({
    required this.store,
    required this.books,
    required this.open,
  });
  final Store store;
  final List<Book> books;
  final ValueChanged<Book> open;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, book) in books.indexed)
        _CatalogueLine(
          number: index + 1,
          store: store,
          book: book,
          open: () => open(book),
          last: index == books.length - 1,
        ),
    ],
  );
}

/// One numbered line of the catalogue: 001 · cover · title · price.
class _CatalogueLine extends StatelessWidget {
  const _CatalogueLine({
    required this.number,
    required this.store,
    required this.book,
    required this.open,
    this.last = false,
  });

  final int number;
  final Store store;
  final Book book;
  final VoidCallback open;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final edition = book.hasEbook && book.hasPrint
        ? 'E-book and print'
        : book.hasEbook
        ? 'E-book'
        : 'Print';
    final prices = [?book.ebookPrice, ?book.printPrice]..sort();
    return InkWell(
      onTap: open,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 34,
              child: Text(
                number.toString().padLeft(3, '0'),
                style: BrandType.display(size: 13, color: muted),
              ),
            ),
            BookCover(store: store, book: book, width: 36, height: 54),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    style: BrandType.body(
                      size: 15,
                      weight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  if (book.alias.isNotEmpty)
                    Text(
                      book.alias,
                      style: BrandType.bangla(size: 14, color: muted),
                    ),
                  Text(
                    '${book.author} · $edition',
                    style: BrandType.body(size: 12, color: muted),
                  ),
                ],
              ),
            ),
            if (prices.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  prices.length > 1
                      ? 'from ${money(prices.first)}'
                      : money(prices.first),
                  style: BrandType.display(size: 15),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The book a signed-in reader opened most recently.
class ContinueReading extends StatefulWidget {
  const ContinueReading({super.key, required this.store, required this.open});

  final Store store;
  final VoidCallback open;

  @override
  State<ContinueReading> createState() => ContinueReadingState();
}

class ContinueReadingState extends State<ContinueReading> {
  late final _auth = widget.store.auth.authStateChanges();
  String? _uid;
  Stream<
    ({Map<String, dynamic> progress, Map<String, dynamic> book, String id})?
  >?
  _latest;

  Stream<
    ({Map<String, dynamic> progress, Map<String, dynamic> book, String id})?
  >
  _watch(String uid) {
    final user = widget.store.db.collection('users').doc(uid);
    return user
        .collection('progress')
        .orderBy('updatedAt', descending: true)
        .limit(1)
        .snapshots()
        .asyncMap((snapshot) async {
          final doc = snapshot.docs.firstOrNull;
          if (doc == null) return null;
          final book = (await user.collection('library').doc(doc.id).get())
              .data();
          return book == null
              ? null
              : (progress: doc.data(), book: book, id: doc.id);
        })
        .handleError((Object _) {});
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _auth,
    initialData: widget.store.auth.currentUser,
    builder: (context, auth) {
      final uid = auth.data?.uid;
      if (uid != _uid) {
        _uid = uid;
        _latest = uid == null ? null : _watch(uid);
      }
      return StreamBuilder(
        stream: _latest,
        builder: (context, snapshot) {
          final latest = snapshot.data;
          if (latest == null) return const SizedBox.shrink();
          final book = Book.fromMap(latest.id, {
            ...latest.book,
            'status': 'archived',
          });
          final chapter =
              ((latest.progress['chapter'] as num?)?.toInt() ?? 0) + 1;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Entrance(
              delay: const Duration(milliseconds: 160),
              child: Material(
                color: paper,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: const BorderSide(color: line),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: widget.open,
                  child: SizedBox(
                    height: 60,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 0, 8, 0),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: BookCover(
                              store: widget.store,
                              book: book,
                              width: 30,
                              height: 44,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: 'আবার পড়ুন',
                                        style: BrandType.body(
                                          size: 13,
                                          weight: FontWeight.w700,
                                          color: green,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ' · ${book.title} · ch. $chapter',
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: BrandType.body(size: 13),
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(
                                      begin: 0,
                                      end: (chapter / 12).clamp(.06, 1),
                                    ),
                                    duration: const Duration(milliseconds: 900),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, value, _) =>
                                        LinearProgressIndicator(
                                          value: value,
                                          minHeight: 3,
                                          backgroundColor: paperDeep,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: paleGreen,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: green,
                              semanticLabel: 'Continue reading',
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
        },
      );
    },
  );
}

class _DiscoveryLink extends StatelessWidget {
  const _DiscoveryLink({required this.open});

  final VoidCallback open;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: open,
    child: Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: card,
        border: Border.all(color: ink),
      ),
      child: Row(
        children: [
          const Icon(Icons.chat_bubble_outline, color: ink, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ask the librarian', style: BrandType.display(size: 17)),
                Text(
                  'Book picks by mood, genre or language, with a reason for each.',
                  style: BrandType.body(size: 12, color: muted),
                ),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward, color: green, size: 20),
        ],
      ),
    ),
  );
}

class BookRow extends StatelessWidget {
  const BookRow({
    super.key,
    required this.store,
    required this.book,
    required this.open,
    this.preferredPrint = false,
  });

  final Store store;
  final Book book;
  final VoidCallback open;
  final bool preferredPrint;

  @override
  Widget build(BuildContext context) {
    final edition = book.hasEbook && book.hasPrint
        ? 'E-book and print'
        : book.hasEbook
        ? 'E-book'
        : 'Print';
    final price = preferredPrint
        ? book.printPrice
        : book.ebookPrice ?? book.printPrice;
    return Column(
      children: [
        InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookCover(store: store, book: book, width: 41, height: 61),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        book.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        book.author,
                        style: const TextStyle(color: muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        edition,
                        style: const TextStyle(color: muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                if (price != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 4),
                    child: Text(
                      money(price),
                      style: BrandType.display(size: 15),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(),
      ],
    );
  }
}

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({
    super.key,
    required this.store,
    required this.select,
  });

  final Store store;
  final ValueChanged<String> select;

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late final _categories = widget.store.categories();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Categories')),
    body: StreamBuilder<List<String>>(
      stream: _categories,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text(displayError(snapshot.error!)));
        }
        final categories = snapshot.data;
        if (categories == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (categories.isEmpty) {
          return const Center(child: Text('No categories are available yet.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: categories.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, index) => ListTile(
            title: Text(categories[index]),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => widget.select(categories[index]),
          ),
        );
      },
    ),
  );
}
