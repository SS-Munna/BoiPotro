import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'crash_reporting.dart';
import 'emulator_callable_unsupported.dart'
    if (dart.library.io) 'emulator_callable_io.dart';
import 'firebase_hosted_options.dart';
import 'hosted_ai.dart';
import 'covers.dart';
import 'hosted_management.dart';
import 'hosted_commerce.dart';

// Boi Potro palette (v2): white pages and near-black ink. Green is for
// actions; charcoal is for special sales and dark banners; marigold is the
// ribbon and the wishlist-offer badge; red is only the regular sale seal.
const paper = Color(0xffffffff);
const paperDeep = Color(0xffefefec);
const card = Color(0xfff6f6f3);
const ink = Color(0xff141414);
const muted = Color(0xff5f5f5f);
const line = Color(0xffe3e3e0);
const green = Color(0xff0b6b53);
const deepGreen = Color(0xff0a5440);
const paleGreen = Color(0xffe4f1ec);
const marigold = Color(0xffe8a33a);
const charcoal = Color(0xff1f2321);
const saleRed = Color(0xffe3262f);
const heart = Color(0xffc2412d);
const leaf = Color(0xff2e6b4f);
const field = card;

class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.language,
    required this.genres,
    required this.description,
    this.alias = '',
    this.authorAlias = '',
    this.authorBio = '',
    this.coverPath = '',
    this.digitalVersion = '',
    this.readingGuide = '',
    this.printPrice,
    this.ebookPrice,
    this.stock = 0,
    this.status = 'published',
    this.featured = false,
    this.popular = false,
    this.salePrice,
    this.saleKind = 'regular',
    this.saleWord = '',
    this.saleStarts,
    this.saleEnds,
    this.saleId = '',
  });

  /// Reads a book defensively: one badly typed field (for example edited by
  /// hand in the console) must not break the whole catalogue.
  factory Book.fromMap(String id, Map<String, dynamic> data) {
    String text(String key, [String fallback = '']) =>
        data[key] is String ? data[key] as String : fallback;
    int? whole(String key) =>
        data[key] is num ? (data[key] as num).toInt() : null;
    DateTime? time(String key) =>
        data[key] is Timestamp ? (data[key] as Timestamp).toDate() : null;
    return Book(
      id: id,
      title: text('title'),
      author: text('author'),
      alias: text('alias'),
      authorAlias: text('authorAlias'),
      authorBio: text('authorBio'),
      language: text('language', 'English'),
      genres: (data['genres'] is List ? data['genres'] as List : const [])
          .whereType<String>()
          .toList(),
      description: text('description'),
      coverPath: text('coverPath'),
      digitalVersion: text('digitalVersion'),
      readingGuide: text('readingGuide'),
      printPrice: whole('printPrice'),
      ebookPrice: whole('ebookPrice'),
      stock: whole('printStock') ?? 0,
      status: text('status', 'draft'),
      featured: data['featured'] == true,
      popular: data['popular'] == true,
      salePrice: whole('salePrice'),
      saleKind: text('saleKind', 'regular'),
      saleWord: text('saleWord'),
      saleStarts: time('saleStarts'),
      saleEnds: time('saleEnds'),
      saleId: text('saleId'),
    );
  }

  final String id, title, author, alias, authorAlias, authorBio, language;
  final String description, coverPath, status, digitalVersion;
  final String readingGuide;
  final List<String> genres;
  final int? printPrice, ebookPrice;
  final int stock;
  final bool featured, popular;

  /// A staff discount on the new print edition. It applies only between
  /// [saleStarts] and [saleEnds]; a `wishlist` sale applies only to readers
  /// who saved the book.
  final int? salePrice;
  final String saleKind, saleWord, saleId;
  final DateTime? saleStarts, saleEnds;

  bool get onSale {
    final now = DateTime.now();
    return printPrice != null &&
        salePrice != null &&
        salePrice! > 0 &&
        salePrice! < printPrice! &&
        saleEnds != null &&
        saleEnds!.isAfter(now) &&
        (saleStarts == null || !saleStarts!.isAfter(now));
  }

  bool get wishlistOnly => saleKind == 'wishlist';

  /// The print price this reader pays now.
  int? priceFor({bool wished = false}) =>
      onSale && (!wishlistOnly || wished) ? salePrice : printPrice;

  /// Whole percent saved by the sale, for the seal.
  int get salePercent =>
      onSale ? (((printPrice! - salePrice!) * 100) / printPrice!).round() : 0;

  bool get hasPrint => printPrice != null;
  bool get hasEbook => ebookPrice != null;

  bool matches(String query) {
    final terms = searchText(query).split(RegExp(r'\s+'));
    final searchable = searchText('$title $alias $author $authorAlias');
    return terms.every(searchable.contains);
  }
}

String searchText(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[’‘\u200c\u200d]'), '')
    .replaceAll("'", '')
    .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
    .trim();

String money(int poisha) {
  final whole = poisha ~/ 100;
  final fraction = poisha.remainder(100).abs();
  return fraction == 0
      ? '৳$whole'
      : '৳$whole.${fraction.toString().padLeft(2, '0')}';
}

String displayError(Object error) {
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-email' => 'Enter a valid email address.',
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'Check your email or username and password.',
      'email-already-in-use' => 'An account already uses this email address.',
      'weak-password' => 'Choose a stronger password.',
      'too-many-requests' => 'Too many attempts. Please try again later.',
      'network-request-failed' => 'Check your connection and try again.',
      'user-disabled' => 'This account is suspended.',
      _ => 'The account request could not be completed. Please try again.',
    };
  }
  if (error is FirebaseException && error.plugin == 'firebase_functions') {
    return error.code == 'internal'
        ? 'The store service could not complete this request.'
        : error.message ??
              'The store service is unavailable. Please try again.';
  }
  if (error is FirebaseException) {
    reportHandledError(error);
    return switch (error.code) {
      'permission-denied' ||
      'unauthorized' => 'You do not have access to this.',
      _ => 'Could not reach the store. Check your connection and try again.',
    };
  }
  return error is FormatException && error.message.isNotEmpty
      ? error.message
      : 'Something went wrong. Please try again.';
}

class Store {
  Store({
    required this.db,
    required this.auth,
    required this.functions,
    required this._storage,
    required this.demo,
    this.onlineDemo = false,
    this.aiApp,
    this.emulatorHost,
  });

  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final FirebaseFunctions functions;
  final FirebaseStorage? _storage;
  final bool demo;
  final bool onlineDemo;
  final FirebaseApp? aiApp;
  final String? emulatorHost;
  final Map<String, Future<Uint8List?>> _coverLoads = {};

  FirebaseStorage get storage =>
      _storage ?? (throw StateError('Cloud book files are unavailable.'));

  static Future<Store> connect() async {
    final platformOptions = kIsWeb
        ? HostedFirebaseOptions.web
        : defaultTargetPlatform == TargetPlatform.iOS
        ? HostedFirebaseOptions.ios
        : null;
    final demo = platformOptions == null && appFlavor == 'demo';
    final onlineDemo = platformOptions != null || appFlavor == 'online';
    const host = String.fromEnvironment(
      'EMULATOR_HOST',
      defaultValue: '10.0.2.2',
    );
    final hostedOptions =
        platformOptions ??
        const FirebaseOptions(
          apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
          appId: String.fromEnvironment('FIREBASE_APP_ID'),
          messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
          projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
          storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
        );
    if (!demo &&
        (hostedOptions.appId.isEmpty ||
            hostedOptions.projectId.isEmpty ||
            hostedOptions.projectId.startsWith('demo-'))) {
      throw const FormatException(
        'Configure this build with an owned Firebase project.',
      );
    }
    final app = await Firebase.initializeApp(
      options: demo
          ? const FirebaseOptions(
              apiKey: 'demo-boipotro-local-key',
              appId: '1:1234567890:android:0123456789abcdef',
              messagingSenderId: '1234567890',
              projectId: 'demo-boipotro',
              storageBucket: 'demo-boipotro.appspot.com',
            )
          : hostedOptions,
    );
    await enableCrashReporting(realProject: !demo);
    final storeAuth = FirebaseAuth.instanceFor(app: app);
    final storeDb = FirebaseFirestore.instanceFor(app: app);
    final storeFunctions = FirebaseFunctions.instanceFor(
      app: app,
      region: 'us-central1',
    );
    final storeStorage = onlineDemo
        ? null
        : FirebaseStorage.instanceFor(app: app);
    FirebaseApp? aiApp;
    if (demo) {
      await storeAuth.useAuthEmulator(host, 9099, automaticHostMapping: false);
      storeDb.useFirestoreEmulator(host, 8080, automaticHostMapping: false);
      await storeStorage!.useStorageEmulator(
        host,
        9199,
        automaticHostMapping: false,
      );
      const aiOptions = FirebaseOptions(
        apiKey: String.fromEnvironment('AI_FIREBASE_API_KEY'),
        appId: String.fromEnvironment('AI_FIREBASE_APP_ID'),
        messagingSenderId: String.fromEnvironment('AI_FIREBASE_SENDER_ID'),
        projectId: String.fromEnvironment('AI_FIREBASE_PROJECT_ID'),
      );
      if (aiOptions.appId.isNotEmpty &&
          aiOptions.projectId.isNotEmpty &&
          !aiOptions.projectId.startsWith('demo-')) {
        try {
          final separateApp = await Firebase.initializeApp(
            name: 'boipotro-ai',
            options: aiOptions,
          );
          const useDebugAppCheck =
              kDebugMode && bool.fromEnvironment('AI_APP_CHECK_DEBUG');
          await FirebaseAppCheck.instanceFor(app: separateApp).activate(
            providerAndroid: useDebugAppCheck
                ? const AndroidDebugProvider()
                : const AndroidPlayIntegrityProvider(),
          );
          aiApp = separateApp;
        } on FirebaseException {
          // A separately configured AI project must not take the local store offline.
        }
      }
    } else {
      aiApp = await configureHostedAI(
        app,
        sideloadedAndroid: appFlavor == 'online',
      );
    }
    return Store(
      db: storeDb,
      auth: storeAuth,
      functions: storeFunctions,
      storage: storeStorage,
      demo: demo,
      onlineDemo: onlineDemo,
      aiApp: aiApp,
      emulatorHost: demo ? host : null,
    );
  }

  Stream<List<Book>> books() => db
      .collection('books')
      .where('status', isEqualTo: 'published')
      .orderBy('publishedAt', descending: true)
      .limit(250)
      .snapshots()
      .map(
        (snapshot) => snapshot.docs
            .map((doc) => Book.fromMap(doc.id, doc.data()))
            .toList(),
      );

  Stream<List<String>> categories() => db
      .collection('categories')
      .where('active', isEqualTo: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => doc.data()['name'])
                .whereType<String>()
                .toList()
              ..sort(),
      );

  Future<Book?> publishedBook(String id) async {
    final doc = await db
        .collection('books')
        .doc(id)
        .get(const GetOptions(source: Source.server));
    final data = doc.data();
    return data?['status'] == 'published' ? Book.fromMap(id, data!) : null;
  }

  Stream<String> role(String uid) =>
      db.collection('access').doc(uid).snapshots().map((snapshot) {
        final data = snapshot.data();
        if (data?['suspended'] == true || data?['active'] == false) {
          return 'customer';
        }
        return data?['role'] as String? ?? 'customer';
      });

  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic> data = const {},
  ]) async {
    if (onlineDemo) {
      if (hostedCommerceActions.contains(name)) {
        return hostedCommerceCall(this, name, data);
      }
      return HostedManagement(this).call(name, data);
    }
    if (emulatorHost case final host?) {
      return callEmulator(
        host,
        name,
        data,
        token: await auth.currentUser?.getIdToken(),
      );
    }
    final response = await functions
        .httpsCallable(name)
        .call<Map<String, dynamic>>(data);
    return response.data;
  }

  Future<Uint8List?> cover(String path) {
    final hosted = onlineDemo && path.startsWith('catalogueCovers/');
    final storage = _storage;
    if (!hosted && storage == null) return Future.value();
    return _coverLoads.putIfAbsent(path, () async {
      try {
        final bytes = hosted
            ? await HostedManagement(this).cover(path)
            : await storage!.ref(path).getData(5 * 1024 * 1024);
        if (_coverLoads.length > 32) _coverLoads.remove(_coverLoads.keys.first);
        return bytes;
      } catch (_) {
        _coverLoads.remove(path);
        rethrow;
      }
    });
  }
}

class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.store,
    required this.book,
    this.width = 48,
    this.height = 70,
  });

  final Store store;
  final Book book;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final seed =
        (store.demo || store.onlineDemo) &&
        (book.coverPath.isEmpty || book.coverPath.contains('/seed.'));
    final asset = seed
        ? switch (book.id) {
            'monsoon' => 'assets/monsoon-cover-art.png',
            'gitanjali' ||
            'sultana' ||
            'pather' => 'assets/${book.id}-cover.webp',
            _ => null,
          }
        : null;
    final fallback = DesignedCover(book: book, width: width, height: height);
    final bundled = book.coverPath.isEmpty || book.coverPath.contains('/seed.')
        ? bundledCovers[book.id]
        : null;
    Widget cover;
    // A real cover always wins over the app's illustrated placeholders.
    if (bundled != null) {
      cover = Image.asset(
        bundled,
        fit: BoxFit.cover,
        cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => fallback,
      );
    } else if (asset != null) {
      final color = book.id == 'sultana'
          ? const Color(0xff352820)
          : const Color(0xff142622);
      cover = Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xff11263d)),
          Image.asset(
            asset,
            fit: BoxFit.cover,
            cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
            excludeFromSemantics: true,
          ),
          if (book.id != 'monsoon')
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.center,
                  colors: [color, Colors.transparent],
                ),
              ),
            ),
          Positioned(
            top: width * .07,
            left: width * .08,
            right: width * .05,
            child: ExcludeSemantics(
              child: Text(
                book.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: const Color(0xfffff8dc),
                  fontSize: width * .13,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      );
    } else if (book.coverPath.isNotEmpty) {
      cover = FutureBuilder<Uint8List?>(
        future: store.cover(book.coverPath),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          return bytes == null
              ? fallback
              : Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => fallback,
                );
        },
      );
    } else {
      cover = fallback;
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: SizedBox(width: width, height: height, child: cover),
    );
  }
}

/// A typeset cover for books without artwork, in the Letterpress series
/// style: each book gets a fixed colour and pattern from its ID, so the
/// whole shelf looks like one designed collection.
class DesignedCover extends StatelessWidget {
  const DesignedCover({
    super.key,
    required this.book,
    required this.width,
    required this.height,
  });

  final Book book;
  final double width, height;

  static const _palettes = [
    (
      background: Color(0xff1f3fbf),
      text: Color(0xfff4efe4),
      accent: Color(0xffb8e04a),
    ),
    (
      background: Color(0xff1c1b18),
      text: Color(0xfff4efe4),
      accent: Color(0xffb8e04a),
    ),
    (
      background: Color(0xffe9e3d6),
      text: Color(0xff1c1b18),
      accent: Color(0xff1f3fbf),
    ),
    (
      background: Color(0xff8c2f1b),
      text: Color(0xfff4efe4),
      accent: Color(0xffe9c46a),
    ),
    (
      background: Color(0xff2f4a3a),
      text: Color(0xfff4efe4),
      accent: Color(0xffe9c46a),
    ),
    (
      background: Color(0xffd9a72b),
      text: Color(0xff1c1b18),
      accent: Color(0xff8c2f1b),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final hash = book.id.codeUnits.fold<int>(
      7,
      (h, c) => (h * 31 + c) & 0x7fffffff,
    );
    final palette = _palettes[hash % _palettes.length];
    final motif = (hash ~/ 7) % 4;
    final bangla = book.language == 'Bangla' && book.alias.isNotEmpty;
    final title = bangla ? book.alias : book.title;
    final unit = width / 100;
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: CustomPaint(
          painter: _CoverMotif(
            motif,
            palette.accent,
            palette.text,
            palette.background,
          ),
          child: ColoredBox(
            color: Colors.transparent,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                unit * 9,
                unit * 9,
                unit * 8,
                unit * 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.author.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: palette.text,
                      fontSize: unit * 6.4,
                      height: 1.15,
                      letterSpacing: unit * .5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(height: unit * 5),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      textScaler: TextScaler.noScaling,
                      style:
                          GoogleFonts.notoSerifBengali(
                            fontWeight: FontWeight.w700,
                          ).copyWith(
                            color: palette.text,
                            fontSize: unit * (bangla ? 15 : 13.5),
                            height: 1.04,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverMotif extends CustomPainter {
  const _CoverMotif(this.motif, this.accent, this.ink, this.background);

  final int motif;
  final Color accent, ink, background;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final accentPaint = Paint()..color = accent;
    final rule = Paint()
      ..color = ink.withValues(alpha: .55)
      ..strokeWidth = w * .012;
    switch (motif) {
      case 0: // a wide band near the foot
        canvas.drawRect(Rect.fromLTWH(0, h * .68, w, h * .12), accentPaint);
      case 1: // a rising sun
        canvas.drawCircle(Offset(w * .72, h * .8), w * .26, accentPaint);
      case 2: // stacked rules, like a title page
        for (var i = 0; i < 5; i++) {
          final y = h * (.66 + i * .055);
          canvas.drawLine(
            Offset(w * .09, y),
            Offset(w * (.91 - i * .1), y),
            rule,
          );
        }
      default: // a half moon on the foot
        canvas.drawArc(
          Rect.fromCircle(center: Offset(w * .5, h), radius: w * .36),
          3.1416,
          3.1416,
          true,
          accentPaint,
        );
    }
    // A thin frame, as on a cloth binding.
    canvas.drawRect(
      Rect.fromLTWH(w * .04, h * .03, w * .92, h * .94),
      Paint()
        ..color = ink.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * .008,
    );
  }

  @override
  bool shouldRepaint(_CoverMotif old) =>
      old.motif != motif ||
      old.accent != accent ||
      old.ink != ink ||
      old.background != background;
}
