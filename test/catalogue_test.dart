import 'package:boipotro/store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const book = Book(
    id: 'sultana',
    title: 'Sultana’s Dream',
    alias: 'সুলতানার স্বপ্ন',
    author: 'Rokeya Sakhawat Hossain',
    authorAlias: 'রোকেয়া সাখাওয়াত হোসেন',
    language: 'English',
    genres: ['Fiction'],
    description: 'A visit to Ladyland.',
    printPrice: 28000,
  );

  test('search matches title and author in both scripts', () {
    expect(book.matches("  SULTANA'S  Dream "), isTrue);
    expect(book.matches('সুলতানার Hossain'), isTrue);
    expect(book.matches('রোকেয়া'), isTrue);
    expect(book.matches('Monsoon'), isFalse);
    expect(book.matches('Ladyland'), isFalse);
  });

  test('display keeps whole taka and centesimal prices accurate', () {
    expect(money(book.printPrice!), '৳280');
    expect(money(9005), '৳90.05');
    expect(money(0), '৳0');
  });

  test('maps a newly published title and both editions', () {
    final stored = Book.fromMap('sample', {
      'title': 'New book',
      'status': 'published',
      'genres': ['Fiction'],
      'printPrice': 15000,
      'ebookPrice': 6000,
      'printStock': 3,
    });
    expect(stored.status, 'published');
    expect(stored.hasPrint && stored.hasEbook, isTrue);
    expect(stored.stock, 3);
    expect(stored.matches('new book'), isTrue);
  });
}
