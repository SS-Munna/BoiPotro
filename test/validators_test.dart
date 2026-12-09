import 'package:boipotro/hosted_commerce.dart';
import 'package:boipotro/store.dart';
import 'package:boipotro/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Bangladeshi mobile numbers', () {
    test('accept common ways of writing the same number', () {
      for (final input in [
        '01712345678',
        '01712-345678',
        '017 1234 5678',
        '+8801712345678',
        '8801712345678',
        '০১৭১২৩৪৫৬৭৮',
      ]) {
        expect(Validate.bdMobile(input), '01712345678', reason: input);
        expect(Validate.phone(input), isNull, reason: input);
      }
    });

    test('reject landlines, wrong operators and wrong lengths', () {
      for (final input in [
        '',
        '0171234567',
        '017123456789',
        '01212345678',
        '0291234567',
        '+1 415 555 0100',
        'abc',
      ]) {
        expect(Validate.phone(input), isNotNull, reason: input);
      }
      expect(Validate.optionalPhone(''), isNull);
      expect(Validate.optionalPhone('123'), isNotNull);
    });
  });

  test('email addresses', () {
    for (final ok in ['reader@example.com', 'a.b+c@mail.example.co.bd']) {
      expect(Validate.email(ok), isNull, reason: ok);
    }
    for (final bad in [
      '',
      'reader',
      'reader@',
      'reader@example',
      'two@@example.com',
      'space in@example.com',
      'reader@-bad.com',
    ]) {
      expect(Validate.email(bad), isNotNull, reason: bad);
    }
  });

  test('new passwords need 8 characters, a letter and a number', () {
    expect(Validate.newPassword('Sample-Reader-Password-73'), isNull);
    expect(Validate.newPassword('short1'), isNotNull);
    expect(Validate.newPassword('onlyletters'), isNotNull);
    expect(Validate.newPassword('12345678'), isNotNull);
    expect(Validate.newPassword(' padded123 '), isNotNull);
    expect(Validate.newPassword('a1' * 65), isNotNull);
  });

  test('names allow Bangla and English but not symbols', () {
    expect(Validate.personName('Nusrat Jahan'), isNull);
    expect(Validate.personName('নুসরাত জাহান'), isNull);
    expect(Validate.personName("O'Brien-Smith"), isNull);
    expect(Validate.personName('A'), isNotNull);
    expect(Validate.personName('R2D2'), isNotNull);
    expect(Validate.personName('<script>'), isNotNull);
    expect(Validate.displayName('Staff applicant 42'), isNull);
    expect(Validate.displayName('12345'), isNotNull);
    expect(Validate.displayName('bad<name>'), isNotNull);
  });

  test('free text trims, limits length and blocks control characters', () {
    expect(Validate.text('   ', label: 'Title'), 'Title is required.');
    expect(Validate.text('ok', label: 'Title', min: 3), isNotNull);
    expect(Validate.text('x' * 11, label: 'Title', max: 10), isNotNull);
    expect(Validate.text('bad\u0000text', label: 'Title'), isNotNull);
    expect(
      Validate.text('১২৩', label: 'Author', needsLetters: true),
      isNotNull,
    );
    expect(Validate.optionalText('', label: 'Alias'), isNull);
    expect(Validate.address('House 12, Road 5, Dhanmondi, Dhaka'), isNull);
    expect(Validate.address('12345678901'), isNotNull);
  });

  group('demo payments', () {
    test('references look like gateway IDs and match the rules pattern', () {
      final ref = demoPaymentRef();
      expect(RegExp(r'^DEMO-[A-F0-9]{12}$').hasMatch(ref), isTrue);
      expect(demoPaymentRef(), isNot(ref));
    });

    test('payment state follows the order', () {
      final cod = {'payment': 'cash-on-delivery', 'paymentStatus': 'due'};
      final bkash = {'payment': 'bkash', 'paymentStatus': 'paid'};
      expect(paymentAfter(cod, 'confirmed'), 'due');
      expect(paymentAfter(cod, 'delivered'), 'paid');
      expect(paymentAfter(cod, 'cancelled'), 'due');
      expect(paymentAfter(bkash, 'cancelled'), 'refunded');
      expect(paymentAfter(bkash, 'delivered'), 'paid');
      expect(
        paymentAfter({'payment': 'cash-on-delivery'}, 'delivered'),
        isNull,
      );
    });

    test('summaries name the method, state and reference', () {
      expect(
        paymentSummary({
          'payment': 'sslcommerz',
          'paymentStatus': 'refunded',
          'paymentRef': 'DEMO-0A1B2C3D4E5F',
        }),
        'SSLCommerz · Refunded (demo) · DEMO-0A1B2C3D4E5F',
      );
      expect(
        paymentSummary({'payment': 'cash-on-delivery', 'paymentStatus': 'due'}),
        'Cash on delivery · Due on delivery',
      );
      expect(paymentSummary({'payment': 'simulated'}), 'Simulated payment');
    });
  });

  test('money is shown from integer poisha without rounding errors', () {
    expect(money(26000), '৳260');
    expect(money(19999), '৳199.99');
    expect(money(5), '৳0.05');
  });

  test('Book.fromMap tolerates missing and mistyped fields', () {
    final book = Book.fromMap('x', {
      'title': 'Rain',
      'genres': ['Fiction', 3, null],
      'printPrice': 12000.0,
      'printStock': '5',
    });
    expect(book.title, 'Rain');
    expect(book.genres, ['Fiction']);
    expect(book.printPrice, 12000);
    expect(book.stock, 0);
    expect(book.status, 'draft');
    expect(book.hasEbook, isFalse);
  });
}
