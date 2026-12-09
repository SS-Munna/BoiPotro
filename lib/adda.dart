import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'brand.dart';
import 'shelf.dart';
import 'shop.dart';
import 'store.dart';

const _kinds = {
  'talk': ('আলাপ', 'Talk', Icons.chat_bubble_outline),
  'spoiler': ('স্পয়লার', 'Spoiler', Icons.visibility_off_outlined),
  'sale': ('বিক্রি', 'For sale', Icons.sell_outlined),
  'wanted': ('খুঁজছি', 'Looking for', Icons.search),
};

/// আড্ডা: readers talk about books and sell used copies to each other.
class AddaScreen extends StatefulWidget {
  const AddaScreen({
    super.key,
    required this.store,
    required this.requireSignIn,
    required this.openBook,
    this.standalone = false,
    this.book,
    this.moderator = false,
  });

  final Store store;
  final Future<bool> Function() requireSignIn;
  final ValueChanged<Book> openBook;
  final bool standalone;

  /// Show only posts about this book, and post about it by default.
  final Book? book;

  /// Staff and admins can remove any post.
  final bool moderator;

  @override
  State<AddaScreen> createState() => _AddaScreenState();
}

class _AddaScreenState extends State<AddaScreen> {
  late final _shop = Shop(widget.store);
  late Stream<List<Post>> _posts = _shop.posts();
  String? _kind;

  Future<void> _write() async {
    if (!await widget.requireSignIn() || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => NewPostScreen(store: widget.store, book: widget.book),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final feed = StreamBuilder<List<Post>>(
      stream: _posts,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return QuietState(
            icon: Icons.cloud_off_outlined,
            title: 'আড্ডা couldn’t load',
            body: displayError(snapshot.error!),
            action: 'Try again',
            onAction: () => setState(() => _posts = _shop.posts()),
          );
        }
        final book = widget.book;
        final all = [
          ...?snapshot.data?.where((p) => book == null || p.bookId == book.id),
        ];
        final posts = [...all.where((p) => _kind == null || p.kind == _kind)];
        return ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: BilingualHeading(
                'আড্ডা',
                book == null
                    ? 'Readers talk, swap and sell'
                    : 'About ${bookNames(book).main}',
                size: 26,
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                children: [
                  _chip(null, 'সব · All'),
                  for (final entry in _kinds.entries)
                    _chip(entry.key, '${entry.value.$1} · ${entry.value.$2}'),
                ],
              ),
            ),
            if (!snapshot.hasData) const LoadingStrip(),
            if (snapshot.hasData && posts.isEmpty)
              all.isNotEmpty && _kind != null
                  ? QuietState(
                      icon: _kinds[_kind]!.$3,
                      title: 'No “${_kinds[_kind]!.$2}” posts yet',
                      body: 'Try another filter, or write one yourself.',
                      action: 'Write a post',
                      onAction: _write,
                    )
                  : QuietState(
                      icon: Icons.forum_outlined,
                      title: 'No posts yet',
                      body: book == null
                          ? 'Start the আড্ডা: share a line you loved, or list a book you’ve finished.'
                          : 'Be the first to talk about this book.',
                      action: 'Write the first one',
                      onAction: _write,
                    ),
            for (final (index, post) in posts.indexed)
              // Keyed by post, so likes and spoiler reveals stay with their
              // own post when new ones arrive at the top.
              Entrance.stagger(
                index,
                key: ValueKey(post.id),
                child: PostCard(
                  store: widget.store,
                  post: post,
                  requireSignIn: widget.requireSignIn,
                  openBook: widget.openBook,
                  moderator: widget.moderator,
                ),
              ),
          ],
        );
      },
    );
    final button = FloatingActionButton.extended(
      heroTag: 'adda-write',
      onPressed: _write,
      backgroundColor: green,
      foregroundColor: Colors.white,
      icon: const Icon(Icons.edit_outlined),
      label: const Text('লিখুন · Post'),
    );
    if (!widget.standalone && widget.book == null) {
      return Stack(
        children: [
          Positioned.fill(child: feed),
          Positioned(right: 16, bottom: 16, child: button),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('আড্ডা')),
      body: feed,
      floatingActionButton: button,
    );
  }

  Widget _chip(String? kind, String label) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: _kind == kind,
      onSelected: (_) => setState(() => _kind = kind),
    ),
  );
}

class PostCard extends StatefulWidget {
  const PostCard({
    super.key,
    required this.store,
    required this.post,
    required this.requireSignIn,
    this.open = true,
    this.openBook,
    this.moderator = false,
    this.onGone,
  });

  final Store store;
  final Post post;
  final Future<bool> Function() requireSignIn;
  final bool open;

  /// Opens the book a post is about, when it is still in the shop.
  final ValueChanged<Book>? openBook;

  /// Staff and admins see “Remove post”.
  final bool moderator;

  /// Called after this post is deleted or removed (the thread page closes).
  final VoidCallback? onGone;

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  late final _shop = Shop(widget.store);
  late final _liked = _shop.liked(widget.post.id);
  bool _revealed = false;

  Future<void> _like() async {
    if (!await widget.requireSignIn() || !mounted) return;
    await attempt(context, () => _shop.toggleLike(widget.post.id));
  }

  void _openThread() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => _PostThread(
        store: widget.store,
        post: widget.post,
        requireSignIn: widget.requireSignIn,
        openBook: widget.openBook,
        moderator: widget.moderator,
      ),
    ),
  );

  Future<void> _openBook() async {
    final open = widget.openBook;
    if (open == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final book = await widget.store.publishedBook(widget.post.bookId);
      if (!mounted) return;
      if (book == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('This book isn’t in the shop any more.'),
          ),
        );
      } else {
        open(book);
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(displayError(error))));
    }
  }

  /// Deletes the reader's own post, or removes someone else's (staff).
  Future<void> _takeDown({required bool mine}) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(mine ? 'Delete this post?' : 'Remove this post?'),
        content: Text(
          mine
              ? 'It disappears from আড্ডা for everyone, along with its replies.'
              : 'Readers will no longer see it. Use this for posts that break the rules.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: saleRed),
            onPressed: () => Navigator.pop(context, true),
            child: Text(mine ? 'Delete' : 'Remove'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final ok = await attempt(
      context,
      () => _shop.setPostStatus(widget.post.id, mine ? 'closed' : 'removed'),
      done: mine ? 'Post deleted' : 'Post removed',
    );
    if (ok) widget.onGone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final kind = _kinds[post.kind] ?? _kinds['talk']!;
    final hidden = post.kind == 'spoiler' && !_revealed;
    final sold = post.status == 'sold';
    final mine =
        post.uid.isNotEmpty && post.uid == widget.store.auth.currentUser?.uid;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: widget.open ? _openThread : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 8, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ReaderAvatar(post.name),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.name,
                            style: BrandType.body(
                              size: 14,
                              weight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${kind.$2} · ${timeAgo(post.createdAt)}',
                            style: BrandType.body(size: 12, color: muted),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      margin: EdgeInsets.only(
                        right: mine || widget.moderator ? 0 : 6,
                      ),
                      decoration: BoxDecoration(
                        color: post.kind == 'sale'
                            ? const Color(0xfffbeedb)
                            : paleGreen,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(kind.$3, size: 14, color: deepGreen),
                          const SizedBox(width: 4),
                          Text(
                            kind.$1,
                            style: BrandType.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: deepGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (mine || widget.moderator)
                      PopupMenuButton<String>(
                        tooltip: 'More',
                        icon: const Icon(Icons.more_vert, color: muted),
                        onSelected: (value) => switch (value) {
                          'sold' => attempt(
                            context,
                            () => _shop.setPostStatus(post.id, 'sold'),
                            done: 'Marked as sold',
                          ),
                          _ => _takeDown(mine: mine),
                        },
                        itemBuilder: (_) => [
                          if (mine && post.kind == 'sale' && !sold)
                            const PopupMenuItem(
                              value: 'sold',
                              child: Text('Mark as sold'),
                            ),
                          PopupMenuItem(
                            value: 'down',
                            child: Text(mine ? 'Delete post' : 'Remove post'),
                          ),
                        ],
                      ),
                  ],
                ),
                if (post.bookTitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: widget.openBook == null || post.bookId.isEmpty
                          ? null
                          : _openBook,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.menu_book_outlined,
                              size: 16,
                              color: deepGreen,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                post.bookTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BrandType.display(
                                  size: 14,
                                  color: deepGreen,
                                ),
                              ),
                            ),
                            if (widget.openBook != null &&
                                post.bookId.isNotEmpty)
                              const Icon(
                                Icons.chevron_right,
                                size: 18,
                                color: deepGreen,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 220),
                  crossFadeState: hidden
                      ? CrossFadeState.showFirst
                      : CrossFadeState.showSecond,
                  firstChild: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Material(
                      color: card,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _revealed = true),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            'স্পয়লার আছে · Contains spoilers. Tap to read.',
                            style: BrandType.body(
                              size: 13,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      post.text,
                      style: BrandType.body(size: 15, height: 1.5),
                    ),
                  ),
                ),
                if (post.kind == 'sale')
                  Padding(
                    padding: const EdgeInsets.only(top: 10, right: 6),
                    child: Row(
                      children: [
                        Text(
                          money(post.price ?? 0),
                          style: BrandType.display(size: 18),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          conditionLabel(post.condition),
                          style: BrandType.body(size: 13, color: muted),
                        ),
                        const Spacer(),
                        if (sold)
                          const StampLabel('Sold', color: saleRed)
                        else
                          Text(
                            'Message the seller →',
                            style: BrandType.body(
                              size: 13,
                              weight: FontWeight.w700,
                              color: green,
                            ),
                          ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    StreamBuilder<bool>(
                      stream: _liked,
                      initialData: false,
                      builder: (context, liked) => TextButton.icon(
                        onPressed: _like,
                        style: TextButton.styleFrom(
                          foregroundColor: liked.data! ? heart : muted,
                        ),
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          transitionBuilder: (child, animation) =>
                              ScaleTransition(
                                scale: CurvedAnimation(
                                  parent: animation,
                                  curve: Curves.easeOutBack,
                                ),
                                child: child,
                              ),
                          child: Icon(
                            liked.data!
                                ? Icons.favorite
                                : Icons.favorite_border,
                            key: ValueKey(liked.data),
                            size: 18,
                          ),
                        ),
                        label: Text('${post.likes}'),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: widget.open ? _openThread : null,
                      style: TextButton.styleFrom(foregroundColor: muted),
                      icon: const Icon(Icons.mode_comment_outlined, size: 18),
                      label: Text(
                        '${post.replies} ${post.replies == 1 ? 'reply' : 'replies'}',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PostThread extends StatefulWidget {
  const _PostThread({
    required this.store,
    required this.post,
    required this.requireSignIn,
    this.openBook,
    this.moderator = false,
  });

  final Store store;
  final Post post;
  final Future<bool> Function() requireSignIn;
  final ValueChanged<Book>? openBook;
  final bool moderator;

  @override
  State<_PostThread> createState() => _PostThreadState();
}

class _PostThreadState extends State<_PostThread> {
  late final _shop = Shop(widget.store);
  late final _post = widget.store.db
      .collection('posts')
      .doc(widget.post.id)
      .snapshots();
  late final _replies = _shop.replies(widget.post.id);
  final _text = TextEditingController();
  bool _busy = false;

  static bool _gone(Post post) =>
      post.status == 'closed' || post.status == 'removed';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send({bool interested = false}) async {
    if (!await widget.requireSignIn() || !mounted) return;
    final text = interested
        ? 'I’m interested in your copy. How can we meet or arrange delivery?'
        : _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => _shop.reply(widget.post.id, text, interested: interested),
      done: interested ? 'Sent · the seller will reply here' : null,
    );
    if (ok && !interested) _text.clear();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.store.auth.currentUser?.uid;
    return StreamBuilder<DocumentSnapshot<Data>>(
      stream: _post,
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final post = data == null
            ? widget.post
            : Post.fromMap(widget.post.id, data);
        final mine = post.uid == me;
        final gone = snapshot.hasData && (data == null || _gone(post));
        return Scaffold(
          appBar: AppBar(title: const Text('আড্ডা · Post')),
          body: gone
              ? const QuietState(
                  icon: Icons.forum_outlined,
                  title: 'This post was deleted',
                  body: 'It’s no longer part of আড্ডা.',
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 20),
                  children: [
                    PostCard(
                      store: widget.store,
                      post: post,
                      requireSignIn: widget.requireSignIn,
                      open: false,
                      openBook: widget.openBook,
                      moderator: widget.moderator,
                      onGone: () {
                        if (mounted) Navigator.of(context).maybePop();
                      },
                    ),
                    if (post.kind == 'sale' && post.status == 'open')
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: mine
                            ? OutlinedButton.icon(
                                onPressed: () => attempt(
                                  context,
                                  () => _shop.setPostStatus(post.id, 'sold'),
                                  done: 'Marked as sold',
                                ),
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Mark as sold'),
                              )
                            : FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _send(interested: true),
                                icon: const Icon(Icons.waving_hand_outlined),
                                label: const Text('আগ্রহী · I’m interested'),
                              ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                      child: Text(
                        'Replies',
                        style: BrandType.display(size: 17),
                      ),
                    ),
                    StreamBuilder<List<Data>>(
                      stream: _replies,
                      builder: (context, replies) {
                        if (!replies.hasData) return const LoadingStrip();
                        if (replies.data!.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'No replies yet. Say something kind.',
                              style: BrandType.body(size: 13, color: muted),
                            ),
                          );
                        }
                        return Column(
                          children: [
                            for (final (index, reply) in replies.data!.indexed)
                              Entrance.stagger(
                                index,
                                key: ValueKey(reply['id']),
                                child: ListTile(
                                  leading: ReaderAvatar(
                                    reply['name'] as String? ?? '?',
                                  ),
                                  title: Text.rich(
                                    TextSpan(
                                      text:
                                          reply['name'] as String? ?? 'Reader',
                                      children: [
                                        TextSpan(
                                          text:
                                              ' · ${timeAgo((reply['createdAt'] as Timestamp?)?.toDate())}',
                                          style: BrandType.body(
                                            size: 12,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    style: BrandType.body(
                                      size: 13,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${reply['interested'] == true ? '🙋 ' : ''}${reply['text']}',
                                    style: BrandType.body(
                                      size: 14,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
          bottomNavigationBar: gone ? null : _replyBar(context),
        );
      },
    );
  }

  Widget _replyBar(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        8,
        12,
        8 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              enabled: !_busy,
              maxLength: 600,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Write a reply',
                counterText: '',
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Send reply',
            onPressed: _busy ? null : _send,
            icon: const Icon(Icons.send),
          ),
        ],
      ),
    ),
  );
}

/// Write a post: talk, spoiler, a copy for sale, or a book you’re looking for.
class NewPostScreen extends StatefulWidget {
  const NewPostScreen({super.key, required this.store, this.book, this.kind});

  final Store store;
  final Book? book;
  final String? kind;

  @override
  State<NewPostScreen> createState() => _NewPostScreenState();
}

class _NewPostScreenState extends State<NewPostScreen> {
  late final _shop = Shop(widget.store);
  late final _books = widget.store.books();
  late String _kind = widget.kind ?? 'talk';
  late Book? _book = widget.book;
  final _text = TextEditingController();
  final _price = TextEditingController();
  String _condition = 'good';
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _price.dispose();
    super.dispose();
  }

  int? get _pricePoisha {
    final value = int.tryParse(_price.text.trim());
    return value == null || value <= 0 ? null : value * 100;
  }

  bool get _ready =>
      _text.text.trim().isNotEmpty &&
      (_kind != 'sale' || (_book != null && _pricePoisha != null));

  Future<void> _post() async {
    if (!_ready || _busy) return;
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => _shop.createPost(
        kind: _kind,
        text: _text.text,
        book: _book,
        price: _pricePoisha,
        condition: _condition,
      ),
      done: 'Posted to আড্ডা',
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('New post')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in _kinds.entries)
              ChoiceChip(
                avatar: Icon(entry.value.$3, size: 16),
                label: Text('${entry.value.$1} · ${entry.value.$2}'),
                selected: _kind == entry.key,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _kind = entry.key),
              ),
          ],
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<Book>>(
          stream: _books,
          builder: (context, snapshot) {
            final books = snapshot.data ?? const <Book>[];
            return DropdownButtonFormField<String>(
              initialValue: _book?.id,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _kind == 'sale'
                    ? 'Which book? (required)'
                    : 'About a book (optional)',
              ),
              items: [
                for (final book in books)
                  DropdownMenuItem(
                    value: book.id,
                    child: Text(
                      '${bookNames(book).main} · ${book.author}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (id) => setState(
                      () => _book = books.where((b) => b.id == id).firstOrNull,
                    ),
            );
          },
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _text,
          enabled: !_busy,
          minLines: 4,
          maxLines: 10,
          maxLength: 1000,
          onChanged: (_) => setState(() {}),
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: switch (_kind) {
              'sale' => 'Describe your copy and where you are',
              'wanted' => 'Which book are you looking for?',
              'spoiler' => 'Your thoughts (hidden until tapped)',
              _ => 'What are you reading? What stayed with you?',
            },
            alignLabelWithHint: true,
          ),
        ),
        if (_kind == 'sale') ...[
          const SizedBox(height: 6),
          TextField(
            controller: _price,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Price in taka',
              prefixText: '৳ ',
              helperText: _book?.printPrice == null
                  ? null
                  : 'New costs ${money(_book!.printPrice!)}. Most used copies sell for 40–60%.',
            ),
          ),
          const SizedBox(height: 14),
          Text('Condition', style: BrandType.body(size: 13, color: muted)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: [
              for (final entry in conditions.entries)
                ButtonSegment(value: entry.key, label: Text(entry.value)),
            ],
            selected: {_condition},
            onSelectionChanged: (value) =>
                setState(() => _condition = value.first),
          ),
          const SizedBox(height: 10),
          Text(
            'Meet in a public place or use a courier. Never send payment before you see the book.',
            style: BrandType.body(size: 12, color: muted),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _ready && !_busy ? _post : null,
          child: Text(_busy ? 'Posting…' : 'Post to আড্ডা'),
        ),
      ],
    ),
  );
}

/// Sell a finished book back to Boi Potro for 40% of the new price.
class SellBackScreen extends StatefulWidget {
  const SellBackScreen({
    super.key,
    required this.store,
    required this.book,
    required this.requireSignIn,
  });

  final Store store;
  final Book book;
  final Future<bool> Function() requireSignIn;

  @override
  State<SellBackScreen> createState() => _SellBackScreenState();
}

class _SellBackScreenState extends State<SellBackScreen> {
  late final _shop = Shop(widget.store);
  String _condition = 'good';
  String _payout = 'credit';
  bool _busy = false;
  bool _sent = false;

  int get _offer => percentOf(widget.book.printPrice!, buybackShare);

  Future<void> _submit() async {
    if (!await widget.requireSignIn() || !mounted) return;
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => _shop.requestBuyback(
        widget.book,
        condition: _condition,
        payout: _payout,
      ),
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _sent = ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sell it back')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Row(
          children: [
            SaleCover(
              store: widget.store,
              book: widget.book,
              width: 72,
              heart: false,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    bookNames(widget.book).main,
                    style: BrandType.display(size: 20),
                  ),
                  Text(
                    widget.book.author,
                    style: BrandType.body(size: 13, color: muted),
                  ),
                  const SizedBox(height: 8),
                  Text('We pay', style: BrandType.body(size: 12, color: muted)),
                  TweenAnimationBuilder<int>(
                    tween: IntTween(begin: 0, end: _offer),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => Text(
                      money(value),
                      style: BrandType.display(size: 30, color: green),
                    ),
                  ),
                  Text(
                    '40% of ${money(widget.book.printPrice!)} new',
                    style: BrandType.body(size: 12, color: muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (_sent)
          Entrance(
            child: Column(
              children: [
                const BrandStamp(size: 110, color: green),
                const SizedBox(height: 14),
                Text(
                  'Request sent',
                  textAlign: TextAlign.center,
                  style: BrandType.display(size: 22),
                ),
                const SizedBox(height: 6),
                Text(
                  'Bring or courier the book to us. Staff check it within two days, then pay ${money(_offer)} as ${_payout == 'credit' ? 'a store-credit code' : 'bKash (demo)'}. Track it in Account → Sell-back requests.',
                  textAlign: TextAlign.center,
                  style: BrandType.body(size: 14, color: muted, height: 1.5),
                ),
              ],
            ),
          )
        else ...[
          Text('Condition', style: BrandType.display(size: 16)),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _condition,
            onChanged: (v) {
              if (!_busy && v != null) setState(() => _condition = v);
            },
            child: Column(
              children: [
                for (final entry in conditions.entries)
                  RadioListTile<String>(
                    value: entry.key,
                    title: Text(entry.value),
                    subtitle: Text(switch (entry.key) {
                      'like-new' => 'No marks, spine uncreased',
                      'good' => 'Light wear, all pages clean',
                      _ => 'Read often, still complete',
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('Get paid as', style: BrandType.display(size: 16)),
          const SizedBox(height: 8),
          RadioGroup<String>(
            groupValue: _payout,
            onChanged: (v) {
              if (!_busy && v != null) setState(() => _payout = v);
            },
            child: Column(
              children: [
                for (final entry in const {
                  'credit': (
                    'Store credit',
                    'A single-use code for your next order',
                  ),
                  'bkash': ('bKash (demo)', 'Recorded as a demo payout'),
                }.entries)
                  RadioListTile<String>(
                    value: entry.key,
                    title: Text(entry.value.$1),
                    subtitle: Text(entry.value.$2),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy ? 'Sending…' : 'Sell it back · get ${money(_offer)}',
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Checked copies go on sale as pre-loved at 60% of the new price.',
            textAlign: TextAlign.center,
            style: BrandType.body(size: 12, color: muted),
          ),
        ],
      ],
    ),
  );
}

/// The reader’s sell-back requests and their store-credit codes.
class MyBuybacksScreen extends StatelessWidget {
  const MyBuybacksScreen({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sell-back requests')),
    body: StreamBuilder<List<Data>>(
      stream: Shop(store).myBuybacks(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return QuietState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t load your requests',
            body: displayError(snapshot.error!),
          );
        }
        if (!snapshot.hasData) return const LoadingStrip();
        if (snapshot.data!.isEmpty) {
          return const QuietState(
            icon: Icons.recycling,
            title: 'Nothing sold back yet',
            body: 'Open any print book you’ve finished and tap “Sell it back”.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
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
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item['title'] as String? ?? '',
                                style: BrandType.display(size: 16),
                              ),
                            ),
                            StampLabel(
                              item['status'] as String? ?? 'submitted',
                              color: switch (item['status']) {
                                'accepted' => green,
                                'rejected' => saleRed,
                                _ => muted,
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${conditionLabel(item['condition'] as String? ?? '')} · ${money((item['offer'] as num?)?.toInt() ?? 0)} as ${item['payout'] == 'credit' ? 'store credit' : 'bKash (demo)'}',
                          style: BrandType.body(size: 13, color: muted),
                        ),
                        if (item['credit'] is String) ...[
                          const SizedBox(height: 8),
                          SelectableText(
                            'Your code: ${item['credit']}',
                            style: BrandType.body(
                              size: 15,
                              weight: FontWeight.w700,
                              color: green,
                            ),
                          ),
                          Text(
                            'Enter it at checkout. It works once, for one year.',
                            style: BrandType.body(size: 12, color: muted),
                          ),
                        ],
                        if (item['paymentRef'] is String)
                          Text(
                            'Paid · ${item['paymentRef']}',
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
