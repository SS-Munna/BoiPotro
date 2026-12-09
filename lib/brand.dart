import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'store.dart';

/// Boi Potro typefaces. Noto Serif Bengali sets display text in both
/// scripts (titles, book names, prices, numbers); Hind Siliguri sets
/// interface and body text in both scripts.
abstract final class BrandType {
  static TextStyle display({
    double size = 24,
    FontWeight weight = FontWeight.w700,
    Color color = ink,
    FontStyle? style,
    double? height,
  }) => GoogleFonts.notoSerifBengali(
    fontSize: size,
    fontWeight: weight,
    color: color,
    fontStyle: style,
    height: height,
  );

  /// Bangla title shown beside an English one (for example `book.alias`).
  static TextStyle bangla({
    double size = 18,
    Color color = ink,
    double? height,
    FontWeight weight = FontWeight.w600,
  }) => GoogleFonts.notoSerifBengali(
    fontSize: size,
    color: color,
    height: height,
    fontWeight: weight,
  );

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color color = ink,
    double? height,
    double? letterSpacing,
  }) => GoogleFonts.hindSiliguri(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  /// Small uppercase label, like a catalogue card heading.
  static TextStyle label({Color color = muted}) =>
      body(size: 11, weight: FontWeight.w700, color: color, letterSpacing: 1.2);

  static TextTheme textTheme(TextTheme base) {
    final bodyTheme = base.apply(
      fontFamily: GoogleFonts.hindSiliguri().fontFamily,
      bodyColor: ink,
      displayColor: ink,
    );
    TextStyle? serif(TextStyle? style, FontWeight weight) => style == null
        ? null
        : display(size: style.fontSize ?? 20, weight: weight);
    return bodyTheme.copyWith(
      displaySmall: serif(bodyTheme.displaySmall, FontWeight.w800),
      headlineLarge: serif(bodyTheme.headlineLarge, FontWeight.w800),
      headlineMedium: display(size: 30, weight: FontWeight.w800, height: 1.08),
      headlineSmall: display(size: 24, weight: FontWeight.w700, height: 1.12),
      titleLarge: display(size: 20, weight: FontWeight.w600, height: 1.2),
      titleMedium: body(size: 16, weight: FontWeight.w600, height: 1.3),
      bodyLarge: body(size: 16, height: 1.5),
      bodyMedium: body(size: 14, height: 1.45),
      labelLarge: body(size: 15, weight: FontWeight.w600),
    );
  }
}

/// The Boi Potro mark: the letter ব whose stem is the spine of an open book.
/// Left of the stem is the letter (its bowl is the left page); right of the
/// stem a second page opens; the marigold ribbon sits in the gutter.
class SpineMark extends StatelessWidget {
  const SpineMark({
    super.key,
    this.height = 32,
    this.color = green,
    this.ribbon = marigold,
  });

  final double height;
  final Color color;
  final Color? ribbon;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(height * 140 / 120, height),
      painter: _SpinePainter(color, ribbon),
    ),
  );
}

class _SpinePainter extends CustomPainter {
  const _SpinePainter(this.color, this.ribbon);

  final Color color;
  final Color? ribbon;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 140, size.height / 120);
    final fill = Paint()..color = color;
    canvas.drawPath(
      Path()
        ..moveTo(6, 32)
        ..cubicTo(28, 36, 48, 22, 72, 22)
        ..lineTo(72, 34)
        ..cubicTo(50, 34, 30, 46, 10, 44)
        ..close(),
      fill,
    );
    canvas.drawRect(const Rect.fromLTRB(66, 22, 80, 110), fill);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(66, 48)
        ..lineTo(8, 86)
        ..quadraticBezierTo(40, 88, 66, 108)
        ..close()
        ..moveTo(66, 64)
        ..lineTo(34, 86)
        ..quadraticBezierTo(52, 88, 66, 96)
        ..close(),
      fill,
    );
    canvas.drawPath(
      Path()
        ..moveTo(80, 25)
        ..cubicTo(96, 17, 116, 17, 132, 23)
        ..lineTo(132, 99)
        ..cubicTo(116, 95, 98, 97, 80, 109),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeJoin = StrokeJoin.round,
    );
    if (ribbon case final ribbonColor?) {
      canvas.drawPath(
        Path()
          ..moveTo(85, 28)
          ..lineTo(94, 28)
          ..lineTo(94, 72)
          ..lineTo(89.5, 66)
          ..lineTo(85, 72)
          ..close(),
        Paint()..color = ribbonColor,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpinePainter old) =>
      old.color != color || old.ribbon != ribbon;
}

/// Mark and Bangla name, for app bars and the drawer.
class Wordmark extends StatelessWidget {
  const Wordmark({
    super.key,
    this.color = green,
    this.size = 25,
    this.english = false,
  });

  final Color color;
  final double size;
  final bool english;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Boi Potro',
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SpineMark(height: size * 1.2, color: color),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'বইপত্র',
                style: BrandType.bangla(size: size, color: color, height: 1.05),
              ),
              if (english)
                Text(
                  'BOI POTRO',
                  style: BrandType.display(
                    size: size * .42,
                    weight: FontWeight.w600,
                    color: color,
                  ).copyWith(letterSpacing: size * .1),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// A round rubber stamp with the mark, used on receipts and confirmations.
class BrandStamp extends StatelessWidget {
  const BrandStamp({
    super.key,
    this.size = 96,
    this.color = green,
    this.angle = -.17,
  });

  final double size;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Transform.rotate(
      angle: angle,
      child: CustomPaint(
        size: Size.square(size),
        painter: _StampPainter(color),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: SpineMark(height: size * .34, color: color, ribbon: null),
          ),
        ),
      ),
    ),
  );
}

class _StampPainter extends CustomPainter {
  const _StampPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(
      center,
      radius - 2,
      paint..strokeWidth = size.width * .035,
    );
    canvas.drawCircle(
      center,
      radius * .62,
      paint..strokeWidth = size.width * .014,
    );
    // Letters around the ring.
    const text = 'বইপত্র · BOI POTRO · বইপত্র · BOI POTRO · ';
    final characters = text.characters.toList();
    final step = 2 * math.pi / characters.length;
    for (final (index, character) in characters.indexed) {
      final painter = TextPainter(
        text: TextSpan(
          text: character,
          style: BrandType.display(
            size: size.width * .085,
            weight: FontWeight.w600,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final theta = -math.pi / 2 + index * step;
      canvas.save();
      canvas.translate(
        center.dx + radius * .81 * math.cos(theta),
        center.dy + radius * .81 * math.sin(theta),
      );
      canvas.rotate(theta + math.pi / 2);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StampPainter old) => old.color != color;
}

/// A rubber-stamp label such as RECEIVED or PACKED.
class StampLabel extends StatelessWidget {
  const StampLabel(
    this.text, {
    super.key,
    this.color = green,
    this.angle = -.05,
  });

  final String text;
  final Color color;
  final double angle;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: DecoratedBox(
      decoration: BoxDecoration(border: Border.all(color: color, width: 2.5)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        child: Text(
          text.toUpperCase(),
          style: BrandType.display(
            size: 15,
            weight: FontWeight.w800,
            color: color,
          ).copyWith(letterSpacing: 1.8),
        ),
      ),
    ),
  );
}

/// The kind of discount badge staff choose for a sale.
enum SaleKind {
  regular('regular'),
  special('special'),
  wishlist('wishlist');

  const SaleKind(this.id);
  final String id;

  static SaleKind parse(Object? value) => SaleKind.values.firstWhere(
    (kind) => kind.id == value,
    orElse: () => SaleKind.regular,
  );
}

/// A round saw-toothed discount seal: red for a regular discount, flag green
/// with a red sun for a special campaign, marigold with a heart for an offer
/// sent to readers who saved the book.
class SaleSeal extends StatefulWidget {
  const SaleSeal({
    super.key,
    required this.percent,
    this.kind = SaleKind.regular,
    this.word,
    this.size = 48,
    this.delay = Duration.zero,
  });

  final int percent;
  final SaleKind kind;
  final String? word;
  final double size;
  final Duration delay;

  @override
  State<SaleSeal> createState() => _SaleSealState();
}

class _SaleSealState extends State<SaleSeal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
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

  String get _label => switch (widget.kind) {
    SaleKind.special => '${widget.percent}% off, special',
    SaleKind.wishlist => '${widget.percent}% off, offer for your wishlist',
    SaleKind.regular => '${widget.percent}% off',
  };

  @override
  Widget build(BuildContext context) {
    final word =
        widget.word ??
        switch (widget.kind) {
          SaleKind.special => 'বিশেষ',
          SaleKind.wishlist => '♥ FOR YOU',
          SaleKind.regular => 'OFF',
        };
    final size = widget.size;
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );
    return Semantics(
      label: _label,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: curve,
          builder: (context, child) => Opacity(
            opacity: _controller.value.clamp(0, 1),
            child: Transform.rotate(
              angle: (1 - curve.value) * -.7,
              child: Transform.scale(
                scale: .4 + .6 * curve.value,
                child: child,
              ),
            ),
          ),
          child: CustomPaint(
            size: Size.square(size),
            painter: _SealPainter(widget.kind),
            child: SizedBox.square(
              dimension: size,
              child: Padding(
                padding: EdgeInsets.all(size * .16),
                child: FittedBox(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${widget.percent}%',
                        textScaler: TextScaler.noScaling,
                        style: BrandType.body(
                          size: 30,
                          weight: FontWeight.w700,
                          color: widget.kind == SaleKind.wishlist
                              ? ink
                              : Colors.white,
                          height: 1,
                        ),
                      ),
                      Text(
                        word,
                        textScaler: TextScaler.noScaling,
                        style: BrandType.body(
                          size: 14,
                          weight: FontWeight.w700,
                          color: widget.kind == SaleKind.wishlist
                              ? ink
                              : Colors.white,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SealPainter extends CustomPainter {
  const _SealPainter(this.kind);

  final SaleKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2, inner = outer * .89;
    const teeth = 20;
    final path = Path();
    for (var i = 0; i < teeth * 2; i++) {
      final r = i.isEven ? outer : inner;
      final a = math.pi * i / teeth - math.pi / 2;
      final point = c + Offset(r * math.cos(a), r * math.sin(a));
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    path.close();
    canvas.drawShadow(path, Colors.black, 3, false);
    final teethColor = switch (kind) {
      SaleKind.special => charcoal,
      SaleKind.wishlist => marigold,
      SaleKind.regular => saleRed,
    };
    canvas.drawPath(path, Paint()..color = teethColor);
    canvas.drawCircle(
      c,
      outer * .76,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = outer * .028
        ..color = switch (kind) {
          SaleKind.special => marigold,
          SaleKind.wishlist => ink.withValues(alpha: .5),
          SaleKind.regular => Colors.white.withValues(alpha: .5),
        },
    );
  }

  @override
  bool shouldRepaint(_SealPainter old) => old.kind != kind;
}

/// Bold current price with the old price struck through beside it.
class PriceTag extends StatelessWidget {
  const PriceTag({
    super.key,
    required this.price,
    this.was,
    this.size = 16,
    this.note,
  });

  final String price;
  final String? was;
  final double size;
  final String? note;

  @override
  Widget build(BuildContext context) => Semantics(
    label: was == null ? price : '$price, was $was',
    child: ExcludeSemantics(
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 6,
        children: [
          Text(
            price,
            style: BrandType.display(size: size, weight: FontWeight.w700),
          ),
          if (was != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                was!,
                style: BrandType.body(
                  size: size * .78,
                  color: const Color(0xff8a8a8a),
                ).copyWith(decoration: TextDecoration.lineThrough),
              ),
            ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                note!,
                style: BrandType.body(
                  size: size * .72,
                  weight: FontWeight.w700,
                  color: saleRed,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Bangla-first heading with the English words small beside it.
class BilingualHeading extends StatelessWidget {
  const BilingualHeading(
    this.bangla,
    this.english, {
    super.key,
    this.size = 20,
    this.trailing,
  });

  final String bangla, english;
  final double size;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: '$bangla, $english',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: bangla,
                    style: BrandType.display(size: size),
                  ),
                  TextSpan(
                    text: '  $english',
                    style: BrandType.body(size: 13, color: muted),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// A heart that fills and pops when a book is saved to the wishlist.
class HeartButton extends StatelessWidget {
  const HeartButton({
    super.key,
    required this.saved,
    required this.onPressed,
    this.size = 22,
    this.filledBackground = true,
  });

  final bool saved;
  final VoidCallback? onPressed;
  final double size;
  final bool filledBackground;

  @override
  Widget build(BuildContext context) => Material(
    color: filledBackground ? Colors.white : Colors.transparent,
    shape: const CircleBorder(),
    elevation: filledBackground ? 1.5 : 0,
    child: IconButton(
      tooltip: saved ? 'Remove from wishlist' : 'Save to wishlist',
      onPressed: onPressed,
      isSelected: saved,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: child,
        ),
        child: Icon(
          saved ? Icons.favorite : Icons.favorite_border,
          key: ValueKey(saved),
          size: size,
          color: saved ? heart : ink,
        ),
      ),
    ),
  );
}

/// Fades and lifts its child in once, after an optional delay, so lists and
/// sections arrive in a gentle stagger. Off when animations are disabled.
class Entrance extends StatefulWidget {
  const Entrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = 14,
  });

  /// Stagger helper: the n-th item waits a little longer, up to a limit.
  Entrance.stagger(int index, {Key? key, required Widget child})
    : this(
        key: key,
        child: child,
        delay: Duration(milliseconds: 60 * math.min(index, 6)),
      );

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );
  late final _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    builder: (context, child) => Opacity(
      opacity: _curve.value,
      child: Transform.translate(
        offset: Offset(0, widget.offset * (1 - _curve.value)),
        child: child,
      ),
    ),
    child: widget.child,
  );
}

/// Shrinks slightly while pressed, for cards and covers that open something.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.label,
    this.radius = 16,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final double radius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    child: GestureDetector(
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: _down ? .97 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    ),
  );
}
