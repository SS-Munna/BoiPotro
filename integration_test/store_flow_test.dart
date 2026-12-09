import 'package:boipotro/main.dart';

import 'test_store.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

Future<void> waitFor(
  WidgetTester tester,
  Finder target, {
  bool scroll = false,
}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 22));
  var drags = 0;
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 120));
    if (target.evaluate().isNotEmpty) return;
    final lists = find.byType(ListView).hitTestable();
    if (scroll && lists.evaluate().isNotEmpty && drags < 12) {
      await tester.drag(lists.first, const Offset(0, -230));
      drags++;
    }
  }
  expect(target, findsWidgets);
}

Future<void> tapLabel(
  WidgetTester tester,
  String label, {
  bool scroll = false,
}) async {
  final labels = find.text(label);
  await waitFor(tester, labels, scroll: scroll);
  final target = labels.last;
  await tester.ensureVisible(target);
  await tester.pump(const Duration(milliseconds: 100));
  final interactive = labels.hitTestable();
  await waitFor(tester, interactive);
  await tester.tap(interactive.last);
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('guest Home, Bangla search, test purchases and saved reading', (
    tester,
  ) async {
    final store = await connectForTest();
    expect(store.onlineDemo, hostedQa);
    await store.auth.signOut();
    await tester.pumpWidget(RepaintBoundary(child: BoiPotro(store: store)));

    await waitFor(tester, find.text('New arrivals'));
    expect(find.text('Search books or authors'), findsOneWidget);
    await captureScreen(tester, 'home');
    await tapLabel(tester, 'Account');
    await waitFor(tester, find.text('Welcome back'));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/login-open-book.png',
      ),
      findsOneWidget,
    );

    await tapLabel(tester, 'Home');
    final search = find.byType(TextField).first;
    await tester.enterText(search, 'সুলতানার');
    await waitFor(tester, find.text('Search results'));
    expect(find.text('Sultana’s Dream'), findsWidgets);
    expect(find.text('The Monsoon Letters'), findsNothing);
    await tester.enterText(search, 'Monsoon');
    FocusManager.instance.primaryFocus?.unfocus();
    await tapLabel(tester, 'The Monsoon Letters');
    await waitFor(tester, find.text('Book details'));
    await captureScreen(tester, 'details');
    await tapLabel(tester, 'E-book', scroll: true);
    await tapLabel(tester, 'Open e-book checkout');
    await waitFor(tester, find.text('Welcome back'));

    final email =
        'reader-${DateTime.now().microsecondsSinceEpoch}@example.test';
    await tapLabel(tester, 'Create an account');
    await waitFor(tester, find.text('Display name'));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'QA Reader');
    await tester.enterText(fields.at(1), email);
    await tester.enterText(fields.at(2), 'Sample-Reader-Password-73');
    FocusManager.instance.primaryFocus?.unfocus();
    await tapLabel(tester, 'Create account');

    await waitFor(tester, find.text('Payment method'), scroll: true);
    await tapLabel(tester, 'SSLCommerz (demo)', scroll: true);
    await waitFor(tester, find.textContaining('with SSLCommerz'), scroll: true);
    await tester.tap(find.textContaining('with SSLCommerz').last);
    await tester.pump(const Duration(milliseconds: 350));
    await tapLabel(tester, 'Confirm payment');
    await tapLabel(tester, 'Read online');
    await waitFor(tester, find.text('The red envelope'));
    await tapLabel(tester, 'Next');
    final uid = store.auth.currentUser!.uid;
    final progress = store.db.doc('users/$uid/progress/monsoon');
    final updated = await progress
        .snapshots(includeMetadataChanges: true)
        .firstWhere(
          (snapshot) =>
              snapshot.data()?['chapter'] == 1 &&
              !snapshot.metadata.hasPendingWrites,
        )
        .timeout(const Duration(seconds: 15));
    expect(updated.data()!['anchor'], greaterThan(0));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpWidget(RepaintBoundary(child: BoiPotro(store: store)));
    await waitFor(tester, find.text('New arrivals'));
    await tapLabel(tester, 'My Library');
    await tapLabel(tester, 'Continue reading');
    await waitFor(tester, find.textContaining('Page 2'));

    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 350));
    await tapLabel(tester, 'Home');
    await tester.enterText(find.byType(TextField).first, 'Monsoon');
    FocusManager.instance.primaryFocus?.unfocus();
    await tapLabel(tester, 'The Monsoon Letters');
    await tapLabel(tester, 'Add to print cart', scroll: true);
    await tapLabel(tester, 'Continue to delivery');
    final delivery = find.byType(TextFormField);
    await tester.enterText(delivery.at(0), 'QA Reader');
    await tester.enterText(delivery.at(1), '01700000000');
    await tester.enterText(delivery.at(2), '123 Test Road, Sample District');
    FocusManager.instance.primaryFocus?.unfocus();
    await tapLabel(tester, 'Place cash-on-delivery order', scroll: true);
    await waitFor(tester, find.text('Print order'));
    expect(find.textContaining('Pending'), findsWidgets);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
