import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart';
import 'adda.dart';
import 'book_page.dart';
import 'brand.dart';
import 'catalogue.dart';
import 'commerce.dart';
import 'discovery.dart';
import 'home.dart';
import 'management.dart';
import 'shelf.dart';
import 'staff_tools.dart';
import 'store.dart';
import 'wishlist.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_imageCredits);
  runApp(const BoiPotro());
}

/// Credits for the bundled covers, author portraits and logos, shown on the
/// licences page with the open-source licences.
Stream<LicenseEntry> _imageCredits() async* {
  for (final (name, file) in const [
    ('Book covers', 'assets/covers/SOURCES.md'),
    ('Author portraits', 'assets/authors/SOURCES.md'),
    ('Publisher and payment logos', 'assets/publishers/SOURCES.md'),
  ]) {
    try {
      yield LicenseEntryWithLineBreaks([
        'Boi Potro · $name',
      ], await rootBundle.loadString(file));
    } catch (_) {
      // A missing credits file shouldn't break the licences page.
    }
  }
}

class BoiPotro extends StatefulWidget {
  const BoiPotro({super.key, this.store});

  final Store? store;

  @override
  State<BoiPotro> createState() => _BoiPotroState();
}

class _BoiPotroState extends State<BoiPotro> {
  final _navigator = GlobalKey<NavigatorState>();
  late Future<Store> _store = _connect();
  Wishes? _wishes;

  Future<Store> _connect() async {
    final store = widget.store ?? await Store.connect();
    if (mounted) {
      setState(() {
        _wishes?.dispose();
        _wishes = Wishes(store, () => _requireSignIn(store));
      });
    }
    return store;
  }

  Future<bool> _requireSignIn(Store store) async {
    if (store.auth.currentUser != null) return true;
    await _navigator.currentState?.push(
      MaterialPageRoute<bool>(builder: (_) => LoginScreen(store: store)),
    );
    return store.auth.currentUser != null;
  }

  @override
  void dispose() {
    _wishes?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Boi Potro',
    navigatorKey: _navigator,
    debugShowCheckedModeBanner: false,
    theme: storeTheme(),
    // Android draws apps edge to edge, under the system navigation buttons.
    // Keep every screen, dialog and sheet above them.
    builder: (context, child) {
      final body = ColoredBox(
        color: paper,
        child: SafeArea(
          top: false,
          left: false,
          right: false,
          child: child ?? const SizedBox.shrink(),
        ),
      );
      return _wishes == null
          ? body
          : WishesScope(wishes: _wishes!, child: body);
    },
    home: FutureBuilder<Store>(
      future: _store,
      builder: (context, snapshot) {
        if (snapshot.hasData) return StoreShell(store: snapshot.data!);
        return Scaffold(
          appBar: AppBar(title: const Text('Boi Potro')),
          body: snapshot.hasError
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          displayError(snapshot.error!),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => setState(() {
                            _store = _connect();
                          }),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                )
              : const Center(child: CircularProgressIndicator()),
        );
      },
    ),
  );
}

ThemeData storeTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: green).copyWith(
    primary: green,
    onPrimary: Colors.white,
    primaryContainer: paleGreen,
    onPrimaryContainer: deepGreen,
    secondary: ink,
    onSecondary: paper,
    surface: paper,
    onSurface: ink,
    onSurfaceVariant: muted,
    surfaceContainerLowest: paper,
    surfaceContainerLow: card,
    surfaceContainer: card,
    surfaceContainerHigh: card,
    surfaceContainerHighest: paperDeep,
    outline: const Color(0xffcfcfcb),
    outlineVariant: line,
    secondaryContainer: paleGreen,
    onSecondaryContainer: deepGreen,
    error: const Color(0xffb3261e),
  );
  RoundedRectangleBorder round(
    double radius, [
    BorderSide side = BorderSide.none,
  ]) => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );
  OutlineInputBorder box(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: paper,
    canvasColor: paper,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
  final text = BrandType.textTheme(base.textTheme);
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: .5,
      shadowColor: line,
      titleTextStyle: BrandType.display(size: 20, weight: FontWeight.w700),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: const DividerThemeData(color: line, space: 1),
    cardTheme: CardThemeData(
      color: paper,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: round(16, const BorderSide(color: line)),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: ink,
      selectedColor: deepGreen,
      selectedTileColor: paleGreen,
      shape: round(12),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: box(line),
      enabledBorder: box(line),
      focusedBorder: box(green, 2),
      errorBorder: box(const Color(0xffb3261e), 1.2),
      focusedErrorBorder: box(const Color(0xffb3261e), 2),
      labelStyle: BrandType.body(color: muted),
      floatingLabelStyle: BrandType.body(
        color: deepGreen,
        weight: FontWeight.w600,
      ),
      hintStyle: BrandType.body(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        backgroundColor: green,
        foregroundColor: Colors.white,
        disabledBackgroundColor: paperDeep,
        disabledForegroundColor: muted,
        textStyle: BrandType.body(size: 15, weight: FontWeight.w700),
        shape: round(14),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(48, 50),
        backgroundColor: ink,
        foregroundColor: paper,
        elevation: 0,
        shape: round(14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ink,
        side: const BorderSide(color: Color(0xffcfcfcb), width: 1.2),
        textStyle: BrandType.body(size: 15, weight: FontWeight.w600),
        shape: round(14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: green,
        minimumSize: const Size(44, 44),
        textStyle: BrandType.body(size: 14, weight: FontWeight.w700),
        shape: round(12),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: paper,
      selectedColor: green,
      secondarySelectedColor: green,
      checkmarkColor: Colors.white,
      labelStyle: BrandType.body(size: 14, color: ink),
      secondaryLabelStyle: BrandType.body(
        size: 14,
        color: Colors.white,
        weight: FontWeight.w600,
      ),
      side: const BorderSide(color: line, width: 1.2),
      shape: const StadiumBorder(),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? green : muted,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: round(5),
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? green : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(Colors.white),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? paper : muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? green : paperDeep,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? green : line,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      shape: round(24),
      titleTextStyle: BrandType.display(size: 20, weight: FontWeight.w700),
      contentTextStyle: BrandType.body(size: 15, height: 1.5),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: paper,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      showDragHandle: true,
      dragHandleColor: line,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ink,
      contentTextStyle: BrandType.body(color: paper),
      actionTextColor: marigold,
      behavior: SnackBarBehavior.floating,
      shape: round(14),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: green,
      linearTrackColor: paleGreen,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: paper,
        foregroundColor: ink,
        selectedBackgroundColor: paleGreen,
        selectedForegroundColor: deepGreen,
        side: const BorderSide(color: line),
      ),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      iconColor: ink,
      collapsedIconColor: ink,
      shape: round(12),
      collapsedShape: round(12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: paper,
      surfaceTintColor: Colors.transparent,
      shape: round(14, const BorderSide(color: line)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: ink,
      unselectedLabelColor: muted,
      indicatorColor: green,
      labelStyle: BrandType.body(size: 14, weight: FontWeight.w700),
      unselectedLabelStyle: BrandType.body(size: 14),
      dividerColor: line,
    ),
  );
}

class StoreShell extends StatefulWidget {
  const StoreShell({super.key, required this.store});

  final Store store;

  @override
  State<StoreShell> createState() => _StoreShellState();
}

class _StoreShellState extends State<StoreShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  int _selected = 0;
  Store get store => widget.store;
  late final _signInChanges = store.auth.authStateChanges();
  Stream<String>? _roles;
  String? _roleUid;

  static const _home = 0, _forYou = 1, _adda = 2, _library = 3, _account = 4;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _poster());
  }

  Future<void> _poster() async {
    final books = await store.books().first.catchError((Object _) => <Book>[]);
    if (!mounted) return;
    final sale = books.where((b) => b.onSale && !b.wishlistOnly).toList();
    final best = sale.fold(0, (m, b) => b.salePercent > m ? b.salePercent : m);
    await maybeShowLaunchPoster(
      context,
      store,
      bestPercent: best,
      onShop: () =>
          _push(SaleScreen(store: store, books: sale, openBook: _openBook)),
    );
  }

  void _select(int tab) => setState(() => _selected = tab);

  void _push(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<bool> _requireSignIn() async {
    if (store.auth.currentUser != null) return true;
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<bool>(builder: (_) => LoginScreen(store: store)));
    return store.auth.currentUser != null;
  }

  void _openBook(Book book) => _push(
    BookDetailScreen(
      store: store,
      book: book,
      requireSignIn: _requireSignIn,
      openBook: _openBook,
    ),
  );

  void _openCatalogue({String? genre, String? query}) => _push(
    CatalogueScreen(
      store: store,
      genre: genre,
      query: query,
      openBook: _openBook,
    ),
  );

  void _openWishlist() => _push(
    WishlistScreen(
      store: store,
      openBook: _openBook,
      requireSignIn: _requireSignIn,
    ),
  );

  void _openCart() =>
      _push(PrintCartScreen(store: store, requireSignIn: _requireSignIn));

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _signInChanges,
    initialData: store.auth.currentUser,
    builder: (context, snapshot) {
      final uid = snapshot.data?.uid;
      if (uid != _roleUid) {
        _roleUid = uid;
        _roles = uid == null ? null : store.role(uid);
      }
      return StreamBuilder<String>(
        stream: _roles,
        key: ValueKey(uid),
        builder: (context, roleSnapshot) {
          final role = roleSnapshot.data;
          final login = _selected == _account && uid == null;
          final saved = WishesScope.of(context)?.ids.length ?? 0;
          return Scaffold(
            key: _scaffold,
            appBar: AppBar(
              titleSpacing: 0,
              backgroundColor: login ? green : paper,
              foregroundColor: login ? Colors.white : ink,
              systemOverlayStyle: login
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              leading: IconButton(
                tooltip: 'Open menu',
                icon: const Icon(Icons.menu),
                onPressed: () => _scaffold.currentState?.openDrawer(),
              ),
              title: Wordmark(color: login ? Colors.white : green),
              actions: [
                if (!login) ...[
                  IconButton(
                    tooltip: 'Wishlist',
                    onPressed: _openWishlist,
                    icon: Badge(
                      isLabelVisible: saved > 0,
                      backgroundColor: heart,
                      label: Text('$saved'),
                      child: const Icon(Icons.favorite_border),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bag',
                    icon: const Icon(Icons.shopping_bag_outlined),
                    onPressed: _openCart,
                  ),
                ],
                const SizedBox(width: 6),
              ],
            ),
            drawer: _drawer(role),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: IndexedStack(
                  index: _selected,
                  children: [
                    HomeFeed(
                      store: store,
                      openBook: _openBook,
                      openCatalogue: _openCatalogue,
                      openDiscovery: () => _select(_forYou),
                      openLibrary: () => _select(_library),
                      openAdda: () => _select(_adda),
                      requireSignIn: _requireSignIn,
                    ),
                    ForYouScreen(store: store, openBook: _openBook),
                    AddaScreen(
                      store: store,
                      requireSignIn: _requireSignIn,
                      openBook: _openBook,
                      moderator: role == 'staff' || role == 'admin',
                    ),
                    LibraryScreen(
                      store: store,
                      requireSignIn: _requireSignIn,
                      browse: () => _select(_home),
                    ),
                    AccountScreen(store: store),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: _bottomBar(),
          );
        },
      );
    },
  );

  Widget _bottomBar() {
    const destinations = [
      (Icons.home_outlined, Icons.home_rounded, 'Home'),
      (Icons.auto_awesome_outlined, Icons.auto_awesome, 'For you'),
      (Icons.forum_outlined, Icons.forum, 'আড্ডা'),
      (Icons.library_books_outlined, Icons.library_books, 'Library'),
      (Icons.person_outline, Icons.person, 'Account'),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: paper,
        border: Border(top: BorderSide(color: line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              for (final (index, destination) in destinations.indexed)
                Expanded(
                  child: Semantics(
                    selected: _selected == index,
                    button: true,
                    label: destination.$3,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _select(index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              width: _selected == index ? 56 : 36,
                              height: 30,
                              decoration: BoxDecoration(
                                color: _selected == index
                                    ? paleGreen
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(15),
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                transitionBuilder: (child, animation) =>
                                    ScaleTransition(
                                      scale: animation,
                                      child: child,
                                    ),
                                child: Icon(
                                  _selected == index
                                      ? destination.$2
                                      : destination.$1,
                                  key: ValueKey(_selected == index),
                                  size: 22,
                                  color: _selected == index ? deepGreen : muted,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            ExcludeSemantics(
                              child: Text(
                                destination.$3,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: BrandType.body(
                                  size: 12,
                                  height: 1.2,
                                  color: _selected == index ? ink : muted,
                                  weight: _selected == index
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _drawer(String? role) {
    Widget entry(
      IconData icon,
      String label,
      VoidCallback open, {
      bool selected = false,
    }) => ListTile(
      leading: Icon(icon, size: 21),
      title: Text(label),
      selected: selected,
      onTap: () {
        _scaffold.currentState?.closeDrawer();
        open();
      },
    );

    void categories() => _push(
      CategoriesScreen(
        store: store,
        select: (genre) => _openCatalogue(genre: genre),
      ),
    );
    final management = role == 'staff' || role == 'admin';
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 9),
              child: Row(
                children: [
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wordmark(english: true),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close menu',
                    onPressed: () => _scaffold.currentState?.closeDrawer(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            entry(
              Icons.home_outlined,
              'Home',
              () => _select(_home),
              selected: _selected == _home,
            ),
            entry(Icons.search, 'Browse catalogue', _openCatalogue),
            entry(Icons.grid_view_outlined, 'Categories', categories),
            entry(
              Icons.auto_awesome_outlined,
              'For you',
              () => _select(_forYou),
              selected: _selected == _forYou,
            ),
            entry(
              Icons.forum_outlined,
              'আড্ডা · Readers',
              () => _select(_adda),
              selected: _selected == _adda,
            ),
            entry(
              Icons.library_books_outlined,
              'My Library',
              () => _select(_library),
              selected: _selected == _library,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(),
            ),
            entry(Icons.favorite_border, 'Wishlist', _openWishlist),
            entry(Icons.shopping_bag_outlined, 'Bag', _openCart),
            entry(
              Icons.receipt_long_outlined,
              'Orders',
              () => _push(
                OrdersScreen(store: store, requireSignIn: _requireSignIn),
              ),
            ),
            entry(Icons.recycling, 'Sell-back requests', () async {
              if (await _requireSignIn() && mounted) {
                _push(MyBuybacksScreen(store: store));
              }
            }),
            entry(
              Icons.person_outline,
              'Account',
              () => _select(_account),
              selected: _selected == _account,
            ),
            entry(Icons.settings_outlined, 'Settings', () async {
              if (await _requireSignIn() && mounted) {
                _push(SettingsScreen(store: store));
              }
            }),
            entry(
              Icons.help_outline,
              'Help and support',
              () => _push(
                HelpScreen(demo: store.demo, onlineDemo: store.onlineDemo),
              ),
            ),
            if (management) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Text('STAFF', style: BrandType.label()),
              ),
              entry(
                Icons.storefront_outlined,
                'Staff tools',
                () => _push(StaffToolsScreen(store: store)),
              ),
              entry(
                Icons.dashboard_customize_outlined,
                'Manage catalogue',
                () => _push(ManageCatalogueScreen(store: store)),
              ),
              entry(
                Icons.local_shipping_outlined,
                'Order fulfillment',
                () => _push(StaffOrdersScreen(store: store)),
              ),
            ],
            if (role == 'admin')
              entry(
                Icons.admin_panel_settings_outlined,
                'Admin dashboard',
                () => _push(AdminDashboardScreen(store: store)),
              ),
          ],
        ),
      ),
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, required this.demo, this.onlineDemo = false});

  final bool demo, onlineDemo;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Help and support')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (onlineDemo)
          const Text(
            'Books, accounts and orders sync across devices. For your class demonstration, use fictional delivery details. Digital demo purchases never charge a payment method.',
          )
        else if (demo)
          const Text(
            'Academic demo. Use fictional delivery details. Print orders stay in the local demo and e-book payments are simulated.',
          ),
        const SizedBox(height: 14),
        Text('Privacy', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(
          onlineDemo
              ? 'Your Firebase account links your orders, library and reading preferences across devices. Print orders store the delivery details you enter.'
              : 'Your account links orders, reading progress and bookmarks to you. Print orders collect a name, phone number and address for fulfillment. You can delete your account in Settings.',
        ),
        const SizedBox(height: 10),
        const Text(
          'When live discovery is configured, the service receives your request and public catalogue information. Reporting a response sends it to the moderation queue.',
        ),
        const SizedBox(height: 18),
        Text('Terms', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text(
          'E-books are for personal reading in My Library. Print prices, stock and delivery charges are confirmed at checkout. Staff must hold the rights to files and covers they publish.',
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => showLicensePage(
            context: context,
            applicationName: 'বইপত্র · Boi Potro',
            applicationLegalese: 'Book covers, author portraits and logos belong to their owners and are credited under “Boi Potro”.',
          ),
          icon: const Icon(Icons.copyright_outlined),
          label: const Text('Licences & image credits'),
        ),
      ],
    ),
  );
}
