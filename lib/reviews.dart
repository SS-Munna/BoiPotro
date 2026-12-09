import 'package:flutter/material.dart';

import 'brand.dart';
import 'shelf.dart';
import 'shop.dart';
import 'store.dart';

/// Ratings and reviews for one book. Only readers who bought it can rate.
class ReviewsScreen extends StatefulWidget {
  const ReviewsScreen({
    super.key,
    required this.store,
    required this.book,
    required this.requireSignIn,
  });

  final Store store;
  final Book book;
  final Future<bool> Function() requireSignIn;

  @override
  State<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends State<ReviewsScreen> {
  late final _shop = Shop(widget.store);
  late final _reviews = _shop.reviewList(widget.book.id);
  late Future<Data?> _proof = _shop.purchaseProof(widget.book.id);
  bool _helpfulFirst = true;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Reviews · ${bookNames(widget.book).main}')),
    body: StreamBuilder<List<Review>>(
      stream: _reviews,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return QuietState(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn’t load reviews',
            body: displayError(snapshot.error!),
          );
        }
        if (!snapshot.hasData) return const LoadingStrip();
        final reviews = [...snapshot.data!]
          ..sort(
            (a, b) => _helpfulFirst
                ? b.helpful.compareTo(a.helpful)
                : (b.createdAt ?? DateTime(2100)).compareTo(
                    a.createdAt ?? DateTime(2100),
                  ),
          );
        final me = widget.store.auth.currentUser?.uid;
        final mine = reviews.where((r) => r.uid == me).firstOrNull;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            _Summary(reviews: reviews),
            const SizedBox(height: 18),
            FutureBuilder<Data?>(
              future: _proof,
              builder: (context, proof) {
                if (me == null) {
                  return _Hint(
                    text: 'Log in to rate a book you bought here.',
                    action: 'Log in',
                    onTap: () async {
                      if (await widget.requireSignIn() && mounted) {
                        setState(
                          () => _proof = _shop.purchaseProof(widget.book.id),
                        );
                      }
                    },
                  );
                }
                if (proof.connectionState != ConnectionState.done) {
                  return const LoadingStrip();
                }
                if (proof.data == null) {
                  return const _Hint(
                    text: 'Only readers who bought this book can rate it. Buy it here and come back to share what you think.',
                  );
                }
                return _ReviewForm(
                  key: ValueKey(mine?.text),
                  shop: _shop,
                  book: widget.book,
                  proof: proof.data!,
                  existing: mine,
                );
              },
            ),
            const SizedBox(height: 18),
            if (reviews.isNotEmpty)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${reviews.length} review${reviews.length == 1 ? '' : 's'}',
                      style: BrandType.display(size: 17),
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: true, label: Text('Most helpful')),
                      ButtonSegment(value: false, label: Text('Newest')),
                    ],
                    selected: {_helpfulFirst},
                    onSelectionChanged: (value) =>
                        setState(() => _helpfulFirst = value.first),
                  ),
                ],
              ),
            for (final (index, review) in reviews.indexed)
              Entrance.stagger(
                index,
                child: ReviewCard(
                  review: review,
                  mine: review.uid == me,
                  onHelpful: me == null || review.uid == me
                      ? null
                      : () => attempt(
                          context,
                          () => _shop.markHelpful(widget.book.id, review.uid),
                          done: 'Thanks · marked helpful',
                        ),
                  onReport: me == null || review.uid == me
                      ? null
                      : () => _report(review),
                  onDelete: review.uid == me
                      ? () => attempt(
                          context,
                          () => _shop.deleteReview(widget.book.id),
                          done: 'Your review was removed',
                        )
                      : null,
                ),
              ),
            const SizedBox(height: 14),
            Text(
              'Only readers who bought the book can rate it. Staff hide reviews that are reported for abuse or ads.',
              style: BrandType.body(size: 12, color: muted),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _report(Review review) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Report this review'),
        children: [
          for (final reason in [
            'Abuse or hate',
            'Advert or spam',
            'Unmarked spoiler',
            'Not about this book',
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, reason),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(reason),
              ),
            ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    await attempt(
      context,
      () => _shop.reportReview(widget.book.id, review, reason),
      done: 'Reported · staff will check it',
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.reviews});
  final List<Review> reviews;

  @override
  Widget build(BuildContext context) {
    final counts = List.filled(6, 0);
    for (final review in reviews) {
      counts[review.rating]++;
    }
    final average = reviews.isEmpty
        ? 0.0
        : reviews.fold(0, (sum, r) => sum + r.rating) / reviews.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Text(
              reviews.isEmpty ? '–' : average.toStringAsFixed(1),
              style: BrandType.display(size: 44, height: 1.1),
            ),
            Stars(rating: average, size: 18),
            const SizedBox(height: 4),
            Text(
              '${reviews.length} buyer${reviews.length == 1 ? '' : 's'}',
              style: BrandType.body(size: 12, color: muted),
            ),
          ],
        ),
        const SizedBox(width: 22),
        Expanded(
          child: Column(
            children: [
              for (var star = 5; star >= 1; star--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 14,
                        child: Text(
                          '$star',
                          style: BrandType.body(size: 12, color: muted),
                        ),
                      ),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: reviews.isEmpty
                                  ? 0
                                  : counts[star] / reviews.length,
                            ),
                            duration: Duration(milliseconds: 500 + star * 60),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, _) =>
                                LinearProgressIndicator(
                                  value: value,
                                  minHeight: 7,
                                  color: marigold,
                                  backgroundColor: paperDeep,
                                ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 26,
                        child: Text(
                          '${counts[star]}',
                          textAlign: TextAlign.right,
                          style: BrandType.body(size: 12, color: muted),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text, this.action, this.onTap});
  final String text;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: card,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Expanded(child: Text(text, style: BrandType.body(size: 13.5))),
        if (action != null) TextButton(onPressed: onTap, child: Text(action!)),
      ],
    ),
  );
}

class _ReviewForm extends StatefulWidget {
  const _ReviewForm({
    super.key,
    required this.shop,
    required this.book,
    required this.proof,
    this.existing,
  });

  final Shop shop;
  final Book book;
  final Data proof;
  final Review? existing;

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  late int _rating = widget.existing?.rating ?? 0;
  late bool _spoiler = widget.existing?.spoiler ?? false;
  late final _text = TextEditingController(text: widget.existing?.text);
  bool _busy = false;

  static const _words = [
    '',
    'Didn’t like it',
    'It was okay',
    'Liked it',
    'Really liked it',
    'Loved it',
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    if (_rating == 0 || _busy) return;
    setState(() => _busy = true);
    await attempt(
      context,
      () => widget.shop.writeReview(
        widget.book.id,
        rating: _rating,
        text: _text.text,
        spoiler: _spoiler,
        proof: widget.proof,
      ),
      done: widget.existing == null
          ? 'Thanks · your review is up'
          : 'Review updated',
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.existing == null ? 'Your review' : 'Edit your review',
          style: BrandType.display(size: 17),
        ),
        Text(
          widget.proof['verified'] == 'ebook'
              ? 'You own the e-book'
              : 'You bought this here',
          style: BrandType.body(
            size: 12,
            color: green,
            weight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          label: 'Rating',
          value: _rating == 0 ? 'Not rated' : '$_rating of 5',
          child: Row(
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  tooltip: '$star star${star == 1 ? '' : 's'}',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _rating = star),
                  icon: AnimatedScale(
                    scale: star <= _rating ? 1.15 : 1,
                    duration: Duration(milliseconds: 160 + star * 40),
                    curve: Curves.easeOutBack,
                    child: Icon(
                      star <= _rating
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: star <= _rating
                          ? marigold
                          : const Color(0xffa9cdbf),
                      size: 32,
                    ),
                  ),
                ),
            ],
          ),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            _words[_rating],
            key: ValueKey(_rating),
            style: BrandType.body(size: 13, weight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _text,
          enabled: !_busy,
          minLines: 2,
          maxLines: 6,
          maxLength: 1500,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'What stayed with you? (optional)',
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _spoiler,
          onChanged: _busy ? null : (value) => setState(() => _spoiler = value),
          title: const Text('Has spoilers'),
          subtitle: const Text('Others tap to reveal it'),
        ),
        const SizedBox(height: 4),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _rating == 0 || _busy ? null : _post,
            child: Text(
              _rating == 0
                  ? 'Tap the stars to rate'
                  : widget.existing == null
                  ? 'Post review'
                  : 'Update review',
            ),
          ),
        ),
      ],
    ),
  );
}

/// One review: avatar, stars, text (hidden if it has spoilers), helpful.
class ReviewCard extends StatefulWidget {
  const ReviewCard({
    super.key,
    required this.review,
    this.compact = false,
    this.mine = false,
    this.onHelpful,
    this.onReport,
    this.onDelete,
  });

  final Review review;
  final bool compact, mine;
  final VoidCallback? onHelpful, onReport, onDelete;

  @override
  State<ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends State<ReviewCard> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    final hidden = review.spoiler && !_revealed;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReaderAvatar(review.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.mine ? '${review.name} (you)' : review.name,
                  style: BrandType.body(size: 14, weight: FontWeight.w700),
                ),
                Row(
                  children: [
                    Stars(rating: review.rating.toDouble(), size: 14),
                    Flexible(
                      child: Text(
                        ' · ${review.verified == 'ebook' ? 'E-book buyer' : 'Bought here'}${review.createdAt == null ? '' : ' · ${shortDate(review.createdAt!)}'}',
                        overflow: TextOverflow.ellipsis,
                        style: BrandType.body(size: 12, color: muted),
                      ),
                    ),
                  ],
                ),
                if (review.text.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 220),
                    crossFadeState: hidden
                        ? CrossFadeState.showFirst
                        : CrossFadeState.showSecond,
                    firstChild: Material(
                      color: card,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _revealed = true),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.visibility_off_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Spoiler · tap to read',
                                style: BrandType.body(
                                  size: 13,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    secondChild: Text(
                      review.text,
                      maxLines: widget.compact ? 4 : null,
                      overflow: widget.compact ? TextOverflow.ellipsis : null,
                      style: BrandType.body(size: 14.5, height: 1.5),
                    ),
                  ),
                ],
                if (!widget.compact)
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: widget.onHelpful,
                        icon: const Icon(Icons.thumb_up_alt_outlined, size: 16),
                        label: Text('Helpful · ${review.helpful}'),
                      ),
                      if (widget.onReport != null)
                        TextButton(
                          onPressed: widget.onReport,
                          style: TextButton.styleFrom(foregroundColor: muted),
                          child: const Text('Report'),
                        ),
                      if (widget.onDelete != null)
                        TextButton(
                          onPressed: widget.onDelete,
                          style: TextButton.styleFrom(foregroundColor: muted),
                          child: const Text('Delete'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
