import 'package:boipotro/discovery.dart';
import 'package:boipotro/store.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _OfflineStore extends Fake implements Store {
  @override
  FirebaseApp? get aiApp => null;
}

const _catalogue = [
  Book(
    id: 'monsoon',
    title: 'The Monsoon Letters',
    author: 'Boi Potro',
    language: 'English',
    genres: ['Mystery', 'Family stories'],
    description: 'A student finds an envelope at Sadarghat.',
  ),
  Book(
    id: 'gitanjali',
    title: 'Gitanjali',
    alias: 'গীতাঞ্জলি',
    author: 'Rabindranath Tagore',
    authorAlias: 'রবীন্দ্রনাথ ঠাকুর',
    language: 'Bangla',
    genres: ['Poetry'],
    description: 'Poems about nature and spirituality.',
  ),
  Book(
    id: 'hidden',
    title: 'The Hidden Mystery',
    author: 'Boi Potro',
    language: 'English',
    genres: ['Mystery'],
    description: 'A secret draft.',
    status: 'draft',
  ),
];

void main() {
  test(
    'the screenshot question and its Bangla equivalent use verified cast notes',
    () async {
      final service = DiscoveryService(_OfflineStore());
      for (final (question, bangla) in [
        ('how many charecters are there?', false),
        ('গল্পে কয়টি চরিত্র আছে?', true),
      ]) {
        final answer = await service.answer(
          _catalogue.first,
          question: question,
          bangla: bangla,
        );
        expect(answer.live, isFalse);
        expect(answer.issue, LiveIssue.setup);
        expect(answer.answer, contains(bangla ? 'চারজন' : 'Four characters'));
        expect(answer.answer, contains(bangla ? 'নীলা' : 'Nila'));
      }
    },
  );

  test(
    'answers use the actual edition and disclose missing cast information',
    () {
      final unknown = Book.fromMap('monsoon', {
        'title': 'Another Book',
        'author': 'Ada',
        'language': 'Bangla',
        'printPrice': 26000,
        'ebookPrice': 9000,
        'status': 'published',
      });
      expect(catalogueAnswer(unknown, 'Who wrote it?', false), contains('Ada'));
      expect(
        catalogueAnswer(unknown, 'বইটির ভাষা কী?', true),
        contains('বাংলা'),
      );
      expect(
        catalogueAnswer(unknown, 'What is the price?', false),
        contains('৳90'),
      );
      expect(
        catalogueAnswer(unknown, 'How many characters?', false),
        contains('does not give'),
      );
      expect(
        catalogueAnswer(unknown, 'What colour is the door?', false),
        contains('do not establish'),
      );
      final withNotes = Book.fromMap('harbour', {
        'title': 'Harbour',
        'readingGuide': 'Three main characters appear in the story. It takes place at a station.',
      });
      expect(
        catalogueAnswer(withNotes, 'How many characters?', false),
        'Three main characters appear in the story.',
      );
    },
  );

  test(
    'finder uses description when published genre metadata is sparse',
    () async {
      final result = await DiscoveryService(_OfflineStore()).discover(
        _catalogue,
        query: 'Looking for a book about Sadarghat',
        genres: {},
        languages: {},
        mood: '',
        bangla: false,
      );
      expect(result.picks.map((pick) => pick.id), ['monsoon']);
      expect(result.live, isFalse);
    },
  );

  test(
    'offline discovery matches bilingual requests without exposing drafts',
    () async {
      final discovery = DiscoveryService(_OfflineStore());
      final mystery = await discovery.discover(
        _catalogue,
        query: 'I want a psychological thriller',
        genres: {},
        languages: {'English'},
        mood: '',
        bangla: false,
      );
      expect(mystery.live, isFalse);
      expect(mystery.picks.map((pick) => pick.id), ['monsoon']);
      expect(mystery.picks.single.reason, contains('Mystery'));

      final poetry = await discovery.discover(
        _catalogue,
        query: 'একটি কবিতার বই চাই',
        genres: {},
        languages: {'Bangla'},
        mood: '',
        bangla: true,
      );
      expect(poetry.live, isFalse);
      expect(poetry.picks.single.id, 'gitanjali');
      expect(poetry.picks.single.introduction, contains('রবীন্দ্রনাথ'));

      final byAlias = await discovery.discover(
        _catalogue,
        query: 'রবীন্দ্রনাথ ঠাকুর',
        genres: {},
        languages: {},
        mood: '',
        bangla: true,
      );
      expect(byAlias.picks.single.id, 'gitanjali');

      final noMatches = await discovery.discover(
        _catalogue,
        query: 'Space propulsion manual',
        genres: {},
        languages: {},
        mood: '',
        bangla: false,
      );
      expect(noMatches.picks, isEmpty);
    },
  );
}
