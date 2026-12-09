import 'store.dart';

/// The printed edition behind a bundled cover: who published it and when.
/// Only editions confirmed from the cover's source record are listed (see
/// assets/covers/SOURCES.md); books without one show no publisher row.
class Edition {
  const Edition(this.publisher, {this.year, this.logo, this.house = false});

  final String publisher;
  final int? year;

  /// A bundled logo in assets/publishers/ (credited in its SOURCES.md).
  final String? logo;

  /// Boi Potro's own book: shown with the shop's mark.
  final bool house;
}

const _upl = 'assets/publishers/upl.png';
const _visvaBharati = 'assets/publishers/visva-bharati.png';

const _editions = <String, Edition>{
  'monsoon': Edition('Boi Potro', house: true),
  'a-golden-age': Edition('Harper', year: 2008),
  'animal-farm': Edition('Secker & Warburg', year: 1945),
  'anandamath': Edition('Orient Paperbacks', year: 2000),
  'banalata-sen': Edition('Signet Press'),
  'chokher-bali': Edition('Vintage Books · Random House India', year: 2012),
  'dakghar': Edition('St. Martin’s Press', year: 1996),
  'ekattorer-dinguli': Edition('Sandhani Prakashani', year: 2013),
  'ghare-baire': Edition('Visva-Bharati', logo: _visvaBharati),
  'hajabarala': Edition('Signet Press'),
  'oshomapto-attojiboni': Edition(
    'The University Press Limited',
    year: 2012,
    logo: _upl,
  ),
  'pride-and-prejudice': Edition('Signet Classics', year: 1961),
  'putul-nacher-itikatha': Edition('National Book Agency'),
  'sultana': Edition('Tara Books', year: 2005),
  'the-crescent-moon': Edition(
    'Macmillan, New York',
    year: 1913,
    logo: 'assets/publishers/macmillan-new-york.png',
  ),
  'the-hungry-tide': Edition('HarperCollins', year: 2004),
  'the-jungle-book': Edition(
    'Macmillan, London',
    year: 1894,
    logo: 'assets/publishers/macmillan-london.jpg',
  ),
  'the-little-prince': Edition('Harcourt', year: 1971),
};

/// The edition to credit for [book], or null. A cover uploaded by staff may
/// be a different edition, so only books still showing the bundled (or the
/// shop's own) cover get one.
Edition? editionOf(Book book) {
  final edition = _editions[book.id];
  if (edition == null) return null;
  final bundledArt =
      book.coverPath.isEmpty || book.coverPath.contains('/seed.');
  return bundledArt ? edition : null;
}
