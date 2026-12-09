import 'package:boipotro/main.dart';

import 'test_store.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _adminPassword = String.fromEnvironment('QA_ADMIN_PASSWORD');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Guest account opens login, administrator approves staff, staff publishes a searchable book',
    (tester) async {
      final store = await connectForTest();
      expect(store.onlineDemo, hostedQa);
      await store.auth.signOut();
      addTearDown(() => store.auth.signOut());
      final suffix = DateTime.now().microsecondsSinceEpoch.toString();
      final staffEmail = 'staff-$suffix@example.test';
      final staffName = 'Staff applicant $suffix';
      const staffPassword = 'LocalFixtureOnly9834';
      final bookTitle = 'Platform Seven $suffix';

      await tester.pumpWidget(RepaintBoundary(child: BoiPotro(store: store)));
      await _visible(tester, find.text('New arrivals'));
      await _tap(tester, find.text('Account'));
      await _visible(tester, find.text('Welcome back'));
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

      await _tap(tester, find.text('Create an account'));
      await _enter(tester, _accountField('Display name'), staffName);
      await _enter(tester, _accountField('Email address'), staffEmail);
      await _enter(tester, _accountField('Password'), staffPassword);
      await _tap(tester, find.text('Apply for staff access'));
      await _enter(
        tester,
        _accountField('Why would you like to join?'),
        'I would like to contribute original titles to the bookstore.',
      );
      await _tap(tester, find.text('Create account'));
      await _staffRegistration(tester);
      expect(find.text('Manage catalogue').hitTestable(), findsNothing);
      await _tap(tester, find.text('Sign out'));

      await _login(
        tester,
        hostedQa ? const String.fromEnvironment('QA_ADMIN_EMAIL') : 'admin',
        _adminPassword,
      );
      await _tap(tester, find.text('Admin dashboard'));
      await _tap(tester, find.text('Staff applications and access'));
      await _visible(tester, find.text(staffName));
      final applications = await store.db
          .collection('staffApplications')
          .where('email', isEqualTo: staffEmail)
          .get();
      final uid = applications.docs.single.id;
      final approve = find.descendant(
        of: find.byKey(ValueKey('$uid:pending')),
        matching: find.text('Approve'),
      );
      await _tap(tester, approve);
      await _visible(tester, find.byKey(ValueKey('$uid:approved')));
      expect(
        (await store.db.collection('access').doc(uid).get()).get('role'),
        'staff',
      );
      await _tap(tester, find.byTooltip('Back'));
      await _tap(tester, find.byTooltip('Back'));
      await _tap(tester, find.text('Sign out'));

      await _login(tester, staffEmail, staffPassword);
      await _visible(tester, find.text('Approved catalogue staff'));
      expect(find.text('Admin dashboard').hitTestable(), findsNothing);
      await _tap(tester, find.text('Manage catalogue'));
      await _tap(tester, find.text('Add book'));
      if (hostedQa) {
        Future<void> field(String label, String value) =>
            _enter(tester, find.byKey(ValueKey('book-field-$label')), value);
        await field('Author', 'Boi Potro QA');
        await field(
          'Short overview',
          'An original story entered by approved staff.',
        );
        await field('Print price (Tk)', '120');
        await field('Print stock', '5');
        await field('Publication rights', 'Original demonstration material');
        await _tap(tester, find.byType(FilterChip).first);
      } else {
        await _tap(tester, find.text('Fill example'));
      }
      await _enter(
        tester,
        find.byKey(const ValueKey('book-field-Title')),
        bookTitle,
      );
      await _tap(tester, find.text('Publish book'));
      await _visible(tester, find.text('Manage catalogue'));
      await _tap(tester, find.byTooltip('Back'));
      await _tap(tester, find.text('Home'));
      await _visible(tester, find.text('New arrivals'));
      await _visible(tester, find.text(bookTitle));

      final search = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Search books or authors',
      );
      await _enter(tester, search, suffix);
      await _visible(tester, find.text('Search results'));
      await _visible(tester, find.text(bookTitle));
    },
    skip: _adminPassword.isEmpty,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

Finder _accountField(String label) =>
    find.byKey(ValueKey('account-field-$label'));

Future<void> _login(
  WidgetTester tester,
  String username,
  String password,
) async {
  await _visible(tester, find.text('Welcome back'));
  await _enter(
    tester,
    _accountField(hostedQa ? 'Email address' : 'Email or username'),
    username,
  );
  await _enter(tester, _accountField('Password'), password);
  await _tap(tester, find.text('Log in'));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _visible(tester, finder);
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(finder.first);
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.tap(finder.hitTestable().first);
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _enter(WidgetTester tester, Finder field, String text) async {
  await _visible(tester, field);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 150));
}

Future<void> _visible(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 150; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 120));
  }
  expect(finder, findsAtLeastNWidgets(1));
}

Future<void> _staffRegistration(WidgetTester tester) async {
  final pending = find.text('Staff application pending approval');
  final error = find.descendant(
    of: find.byKey(const ValueKey('account-form-error')),
    matching: find.byType(Text),
  );
  final deadline = DateTime.now().add(const Duration(seconds: 50));
  while (DateTime.now().isBefore(deadline)) {
    if (pending.evaluate().isNotEmpty) return;
    if (error.evaluate().isNotEmpty) {
      fail(
        'Staff registration showed: ${tester.widget<Text>(error.first).data}',
      );
    }
    await tester.pump(const Duration(milliseconds: 150));
  }
  final status = [
    'Creating account…',
    'Saving profile…',
    'Submitting application…',
    'Create account',
  ].where((message) => find.text(message).evaluate().isNotEmpty).firstOrNull;
  fail(
    'Staff registration did not reach pending approval. Visible action: ${status ?? 'none'}.',
  );
}
