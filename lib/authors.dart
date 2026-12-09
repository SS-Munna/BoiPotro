import 'package:flutter/material.dart';

import 'shelf.dart';
import 'store.dart';

/// Authors with a portrait bundled in assets/authors/ (one square JPEG each,
/// named by [authorSlug]). Sources and licences: assets/authors/SOURCES.md.
const _portraits = {
  'amitav-ghosh',
  'antoine-de-saint-exupery',
  'bankim-chandra-chattopadhyay',
  'bibhutibhushan-bandyopadhyay',
  'dakshinaranjan-mitra-majumder',
  'george-orwell',
  'humayun-ahmed',
  'jahanara-imam',
  'jane-austen',
  'jibanananda-das',
  'kazi-nazrul-islam',
  'lewis-carroll',
  'manik-bandopadhyay',
  'michael-madhusudan-dutt',
  'muhammed-zafar-iqbal',
  'rabindranath-tagore',
  'rokeya-sakhawat-hossain',
  'rudyard-kipling',
  'sarat-chandra-chattopadhyay',
  'satyajit-ray',
  'sharadindu-bandyopadhyay',
  'sheikh-mujibur-rahman',
  'sukumar-ray',
  'syed-waliullah',
  'tahmima-anam',
  'upendrakishore-ray-chowdhury',
  'zahir-raihan',
};

const _plain = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ä': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'ú': 'u',
  'ü': 'u',
};

/// "Antoine de Saint-Exupéry" → "antoine-de-saint-exupery".
String authorSlug(String name) => name
    .toLowerCase()
    .split('')
    .map((c) => _plain[c] ?? c)
    .join()
    .replaceAll(RegExp('[^a-z]+'), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// The bundled portrait for [author], or null when there isn't one.
String? authorPhoto(String author) {
  final slug = authorSlug(author);
  return _portraits.contains(slug) ? 'assets/authors/$slug.jpg' : null;
}

/// A round author portrait. Falls back to the initial-letter avatar for
/// authors without a photo (or while the image can't be read).
class AuthorAvatar extends StatelessWidget {
  const AuthorAvatar(this.author, {super.key, this.initial, this.size = 36});

  /// The author's English name, used to find the portrait.
  final String author;

  /// The name the fallback avatar takes its letter from (e.g. the Bangla name).
  final String? initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = ReaderAvatar(initial ?? author, size: size);
    final photo = authorPhoto(author);
    if (photo == null) return fallback;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(1.5),
        decoration: const BoxDecoration(color: line, shape: BoxShape.circle),
        child: ClipOval(
          child: Image.asset(
            photo,
            fit: BoxFit.cover,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
            errorBuilder: (_, _, _) => fallback,
          ),
        ),
      ),
    );
  }
}
