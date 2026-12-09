import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

import 'hosted_commerce.dart';
import 'store.dart';
import 'validators.dart';

class ManageCatalogueScreen extends StatelessWidget {
  const ManageCatalogueScreen({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: store,
    title: 'Manage catalogue',
    builder: (context, _) => _DocumentList(
      query: store.db.collection('books'),
      empty: 'Add the first title to your catalogue.',
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Published titles appear in New arrivals, search and discovery.',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () => _open(context, _EditBookScreen(store: store)),
            icon: const Icon(Icons.add),
            label: const Text('Add book'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Manage categories'),
            leading: const Icon(Icons.category_outlined),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(context, _ManageCategoriesScreen(store: store)),
          ),
          const Divider(),
          const SizedBox(height: 6),
        ],
      ),
      newestFirst: 'updatedAt',
      sort: (a, b) => _compareRecent(a.data(), b.data(), 'updatedAt'),
      item: (context, snapshot) {
        final data = snapshot.data();
        final book = Book.fromMap(snapshot.id, data);
        return ListTile(
          minVerticalPadding: 8,
          contentPadding: EdgeInsets.zero,
          leading: BookCover(store: store, book: book, width: 39, height: 58),
          title: Text(
            book.title,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            '${book.author}\n${_capitalize(book.status)}${book.hasPrint ? ' · ${book.stock} in stock' : ''}',
          ),
          isThreeLine: true,
          trailing: const Icon(Icons.edit_outlined),
          onTap: () => _open(
            context,
            _EditBookScreen(store: store, id: snapshot.id, initial: data),
          ),
        );
      },
    ),
  );
}

class _EditBookScreen extends StatefulWidget {
  const _EditBookScreen({required this.store, this.id, this.initial});

  final Store store;
  final String? id;
  final Map<String, dynamic>? initial;

  @override
  State<_EditBookScreen> createState() => _EditBookScreenState();
}

typedef _SelectedFile = ({String name, String? extension, Uint8List bytes});

class _EditBookScreenState extends State<_EditBookScreen> {
  final _form = GlobalKey<FormState>();
  late final String _bookId;
  late final TextEditingController _title;
  late final TextEditingController _author;
  late final TextEditingController _alias;
  late final TextEditingController _authorBio;
  late final TextEditingController _description;
  late final TextEditingController _printPrice;
  late final TextEditingController _ebookPrice;
  late final TextEditingController _stock;
  late final TextEditingController _rights;
  late final TextEditingController _readingGuide;
  late final Set<String> _genres;
  late final bool _initialAssistant;
  late bool _assistantAllowed;
  late String _language;
  _SelectedFile? _cover;
  _SelectedFile? _ebook;
  String? _coverUpload;
  String? _ebookUpload;
  bool _working = false;
  String? _error;

  bool get _isNew => widget.id == null;
  String get _status => widget.initial?['status'] as String? ?? 'draft';
  bool get _hasEbook =>
      widget.initial?['hasEbook'] == true ||
      widget.initial?['ebookPrice'] is int;

  @override
  void initState() {
    super.initState();
    final data = widget.initial ?? {};
    _bookId = widget.id ?? widget.store.db.collection('books').doc().id;
    _title = TextEditingController(text: data['title'] as String?);
    _author = TextEditingController(text: data['author'] as String?);
    _alias = TextEditingController(text: data['alias'] as String?);
    _authorBio = TextEditingController(text: data['authorBio'] as String?);
    _description = TextEditingController(text: data['description'] as String?);
    _printPrice = TextEditingController(text: _takaText(data['printPrice']));
    _ebookPrice = TextEditingController(text: _takaText(data['ebookPrice']));
    _stock = TextEditingController(text: (data['printStock'] ?? 0).toString());
    _rights = TextEditingController(text: data['rights'] as String?);
    _readingGuide = TextEditingController(
      text: data['readingGuide'] as String?,
    );
    _initialAssistant = data['assistantAllowed'] == true;
    _assistantAllowed = _initialAssistant;
    _language = data['language'] == 'Bangla' ? 'Bangla' : 'English';
    _genres = (data['genres'] as List? ?? const []).whereType<String>().toSet();
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _author,
      _alias,
      _authorBio,
      _description,
      _printPrice,
      _ebookPrice,
      _stock,
      _rights,
      _readingGuide,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _fillExample() {
    setState(() {
      _title.text = 'Platform Seven';
      _author.text = 'Boi Potro';
      _description.text = 'A student at Kamalapur station finds two tickets issued to the same passenger on the same morning.';
      _authorBio.text = 'An original short story from Boi Potro.';
      _language = 'English';
      _genres.addAll(['Mystery', 'Fiction']);
      _printPrice.text = '190';
      _stock.text = '12';
      _rights.text = 'Original sample by Boi Potro.';
      _error = null;
    });
  }

  Future<void> _pickFile({required bool cover}) async {
    try {
      final selected = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: cover ? ['jpg', 'jpeg', 'png', 'webp'] : ['txt'],
      );
      if (selected.isEmpty || !mounted) return;
      final file = selected.single;
      final limit = cover
          ? (widget.store.onlineDemo ? 700000 : 4 * 1024 * 1024)
          : 400000;
      final collected = BytesBuilder(copy: false);
      await for (final chunk in file.readAsByteStream()) {
        if (collected.length + chunk.length > limit) {
          throw FormatException(
            cover
                ? (widget.store.onlineDemo
                      ? 'Use a cover of 700 KB or less.'
                      : 'Use a cover image no larger than 4 MB.')
                : 'Use a text file no larger than 400 KB.',
          );
        }
        collected.add(chunk);
      }
      final bytes = collected.takeBytes();
      if (bytes.isEmpty) {
        throw const FormatException('Choose a file that is not empty.');
      }
      if (!cover && utf8.decode(bytes).trim().isEmpty) {
        throw const FormatException('The text file is empty.');
      }
      if (!mounted) return;
      final selection = (
        name: file.name,
        extension: file.extension,
        bytes: bytes,
      );
      setState(() {
        _error = null;
        if (cover) {
          _cover = selection;
          _coverUpload = null;
        } else {
          _ebook = selection;
          _ebookUpload = null;
        }
      });
    } on FormatException catch (error) {
      if (mounted) {
        setState(
          () => _error = error.source != null
              ? 'Use a UTF-8 encoded text file.'
              : error.message,
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    }
  }

  Future<String> _stage(
    _SelectedFile file,
    String uid, {
    required bool cover,
  }) async {
    final contentType = cover
        ? switch (file.extension?.toLowerCase()) {
            'png' => 'image/png',
            'webp' => 'image/webp',
            'jpg' || 'jpeg' => 'image/jpeg',
            _ => throw const FormatException(
              'Choose a JPEG, PNG or WebP image.',
            ),
          }
        : 'text/plain';
    final uploadId = widget.store.db.collection('books').doc().id;
    final path = 'staging/$uid/$_bookId/$uploadId';
    await widget.store.storage
        .ref(path)
        .putData(file.bytes, SettableMetadata(contentType: contentType));
    return path;
  }

  Future<void> _save({required bool publish}) async {
    if (_working || !_form.currentState!.validate()) return;
    final printPrice = _parseTaka(_printPrice.text);
    final ebookPrice = _parseTaka(_ebookPrice.text);
    final problem = switch ((printPrice, ebookPrice)) {
      (null, null) => 'Set a price for at least one edition.',
      (_, final int _) when !_hasEbook && _ebook == null =>
        'Add a UTF-8 text file for the e-book edition.',
      (_, null) when _ebook != null =>
        'Set an e-book price for the chosen text file.',
      _ when _genres.isEmpty => 'Choose at least one category.',
      _ when _genres.length > 10 => 'Choose up to 10 categories.',
      _ => null,
    };
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final user = widget.store.auth.currentUser!;
      await user.getIdToken(true);
      if (_cover case final cover? when !widget.store.onlineDemo) {
        _coverUpload ??= await _stage(cover, user.uid, cover: true);
      }
      if (_ebook case final ebook? when !widget.store.onlineDemo) {
        _ebookUpload ??= await _stage(ebook, user.uid, cover: false);
      }
      await widget.store.call('saveBook', {
        'bookId': _bookId,
        'title': _title.text.trim(),
        'author': _author.text.trim(),
        'alias': _alias.text.trim(),
        'authorBio': _authorBio.text.trim(),
        'description': _description.text.trim(),
        'language': _language,
        'genres': _genres.toList(),
        'rights': _rights.text.trim(),
        'readingGuide': _readingGuide.text.trim(),
        // Send the permission only when it applies to a new file or was changed,
        // so saving other details never resets an edition's existing setting.
        if (_ebook != null || _assistantAllowed != _initialAssistant)
          'assistantAllowed': _assistantAllowed,
        'printPrice': printPrice,
        'ebookPrice': ebookPrice,
        'printStock': printPrice == null
            ? 0
            : int.tryParse(_stock.text.trim()) ?? 0,
        if (!_isNew) 'expectedPrintStock': widget.initial?['printStock'] ?? 0,
        if (!_isNew)
          'expectedUpdatedAt': (widget.initial?['updatedAt'] as Timestamp?)
              ?.millisecondsSinceEpoch,
        'coverUpload': ?_coverUpload,
        'ebookUpload': ?_ebookUpload,
        if (widget.store.onlineDemo && _cover != null)
          'coverBytes': _cover!.bytes,
        if (widget.store.onlineDemo && _ebook != null)
          'editionText': utf8.decode(_ebook!.bytes),
        'publish': publish,
      });
      if (!mounted) return;
      _notice(
        context,
        publish
            ? 'Published ${_title.text.trim()}. Find it on Home and in search.'
            : 'Draft saved.',
      );
      Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _changeStatus(String status) async {
    final archive = status == 'archived';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(archive ? 'Archive this book?' : 'Unpublish this book?'),
        content: const Text(
          'The title will leave the public catalogue. Existing e-book purchases stay in readers’ libraries.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(archive ? 'Archive' : 'Unpublish'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _working = true);
    try {
      await _staffCall(widget.store, 'setBookStatus', {
        'bookId': _bookId,
        'status': status,
      });
      if (!mounted) return;
      _notice(context, archive ? 'Book archived.' : 'Book unpublished.');
      Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: widget.store,
    title: 'Staff catalogue',
    builder: (context, _) => _ManagementScroll(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isNew ? 'Add a book' : 'Edit book',
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (_isNew && widget.store.demo)
                  TextButton(
                    onPressed: _working ? null : _fillExample,
                    child: const Text('Fill example'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Publish to the catalogue and Home’s New arrivals.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 14),
            _EditorField(
              label: 'Title',
              controller: _title,
              maxLength: 160,
              validator: (value) =>
                  Validate.text(value, label: 'Title', max: 160),
            ),
            _EditorField(
              label: 'Author',
              controller: _author,
              maxLength: 160,
              validator: (value) => Validate.text(
                value,
                label: 'Author',
                min: 2,
                max: 160,
                needsLetters: true,
              ),
            ),
            _EditorField(
              label: 'Alternate title (optional)',
              controller: _alias,
              maxLength: 160,
              validator: (value) => Validate.optionalText(
                value,
                label: 'Alternate title',
                max: 160,
              ),
            ),
            const Text(
              'Categories',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: widget.store.db
                  .collection('categories')
                  .where('active', isEqualTo: true)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(displayError(snapshot.error!));
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final names = {
                  ..._genres,
                  ...snapshot.data!.docs
                      .map((doc) => doc.data()['name'])
                      .whereType<String>(),
                }.toList()..sort();
                if (names.isEmpty) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _open(
                        context,
                        _EditCategoryScreen(store: widget.store),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('Create the first category'),
                    ),
                  );
                }
                return Wrap(
                  spacing: 7,
                  children: names
                      .map(
                        (name) => FilterChip(
                          label: Text(name),
                          selected: _genres.contains(name),
                          onSelected: _working
                              ? null
                              : (selected) => setState(() {
                                  if (selected) {
                                    _genres.add(name);
                                  } else {
                                    _genres.remove(name);
                                  }
                                }),
                        ),
                      )
                      .toList(),
                );
              },
            ),
            const SizedBox(height: 10),
            _EditorField(
              label: 'Short overview',
              controller: _description,
              maxLength: 1600,
              lines: 3,
              validator: (value) => Validate.text(
                value,
                label: 'Overview',
                min: 10,
                max: 1600,
                needsLetters: true,
              ),
            ),
            _EditorField(
              label: 'About the author (optional)',
              controller: _authorBio,
              maxLength: 1000,
              validator: (value) => Validate.optionalText(
                value,
                label: 'About the author',
                max: 1000,
              ),
              lines: 2,
            ),
            LayoutBuilder(
              builder: (context, constraints) {
                final prices = [
                  _EditorField(
                    label: 'Print price (Tk)',
                    controller: _printPrice,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: takaInput,
                    validator: _priceError,
                  ),
                  _EditorField(
                    label: 'E-book price (Tk)',
                    controller: _ebookPrice,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: takaInput,
                    validator: _priceError,
                  ),
                ];
                if (constraints.maxWidth /
                        MediaQuery.textScalerOf(context).scale(1) <
                    280) {
                  return Column(children: prices);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: prices[0]),
                    const SizedBox(width: 12),
                    Expanded(child: prices[1]),
                  ],
                );
              },
            ),
            _EditorField(
              label: 'Print stock',
              controller: _stock,
              keyboardType: TextInputType.number,
              inputFormatters: wholeNumberInput,
              validator: (value) {
                final count = int.tryParse((value ?? '').trim());
                return _printPrice.text.trim().isEmpty ||
                        count != null && count >= 0 && count <= 100000
                    ? null
                    : 'Enter a number between 0 and 100,000.';
              },
            ),
            DropdownButtonFormField<String>(
              key: ValueKey(_language),
              initialValue: _language,
              decoration: const InputDecoration(labelText: 'Language'),
              items: const [
                DropdownMenuItem(value: 'English', child: Text('English')),
                DropdownMenuItem(
                  value: 'Bangla',
                  child: Text('বাংলা / Bangla'),
                ),
              ],
              onChanged: _working
                  ? null
                  : (value) => setState(() => _language = value ?? 'English'),
            ),
            const SizedBox(height: 14),
            _EditorField(
              label: 'Publication rights',
              controller: _rights,
              maxLength: 450,
              validator: (value) => Validate.text(
                value,
                label: 'Publication rights',
                min: 3,
                max: 450,
                needsLetters: true,
              ),
              hint: 'e.g. Original text or authorised edition',
            ),
            _FileRow(
              label: 'Cover image',
              detail:
                  _cover?.name ??
                  ((widget.initial?['coverPath'] as String?)?.isNotEmpty == true
                      ? 'Current cover · tap to replace'
                      : (widget.store.onlineDemo
                            ? 'JPEG, PNG or WebP · up to 700 KB'
                            : 'JPEG, PNG or WebP · optional')),
              icon: Icons.image_outlined,
              onTap: _working ? null : () => _pickFile(cover: true),
              onClear: _cover == null || _working
                  ? null
                  : () => setState(() {
                      _cover = null;
                      _coverUpload = null;
                    }),
            ),
            const SizedBox(height: 8),
            _FileRow(
              label: 'E-book file',
              detail:
                  _ebook?.name ??
                  (_hasEbook
                      ? 'Current edition · tap to replace'
                      : 'UTF-8 text file (.txt)'),
              icon: Icons.menu_book_outlined,
              onTap: _working ? null : () => _pickFile(cover: false),
              onClear: _ebook == null || _working
                  ? null
                  : () => setState(() {
                      _ebook = null;
                      _ebookUpload = null;
                    }),
            ),
            if (_ebook != null || _hasEbook)
              SwitchListTile(
                key: const ValueKey('book-assistant-excerpts'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow excerpts in the reading assistant'),
                subtitle: const Text(
                  'Readers can share up to 400 characters they select. Turn this on only if the publication rights allow it.',
                ),
                value: _assistantAllowed,
                onChanged: _working
                    ? null
                    : (value) => setState(() => _assistantAllowed = value),
              ),
            const SizedBox(height: 14),
            _EditorField(
              label: 'Reading guide for the assistant (optional)',
              controller: _readingGuide,
              maxLength: 800,
              validator: (value) => Validate.optionalText(
                value,
                label: 'Reading guide',
                max: 800,
              ),
              lines: 4,
              hint: 'Main characters, setting and themes, without spoilers',
            ),
            if (_error case final error?) ...[
              _ManagementError(error),
              const SizedBox(height: 12),
            ],
            FilledButton(
              onPressed: _working ? null : () => _save(publish: true),
              child: Text(
                _working
                    ? 'Saving…'
                    : _status == 'published'
                    ? 'Save changes'
                    : 'Publish book',
              ),
            ),
            if (_status != 'published')
              TextButton(
                onPressed: _working ? null : () => _save(publish: false),
                child: const Text('Save draft'),
              ),
            if (!_isNew) ...[
              if (_status == 'published')
                TextButton(
                  onPressed: _working ? null : () => _changeStatus('draft'),
                  child: const Text('Unpublish'),
                ),
              if (_status != 'archived')
                TextButton(
                  onPressed: _working ? null : () => _changeStatus('archived'),
                  child: const Text('Archive book'),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.label,
    required this.detail,
    required this.icon,
    this.onTap,
    this.onClear,
  });

  final String label;
  final String detail;
  final IconData icon;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: ListTile(
      onTap: onTap,
      leading: Icon(icon, color: deepGreen),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(detail),
      trailing: onClear == null
          ? const Icon(Icons.upload_outlined)
          : IconButton(
              tooltip: 'Clear selection',
              onPressed: onClear,
              icon: const Icon(Icons.close),
            ),
    ),
  );
}

class _ManageCategoriesScreen extends StatelessWidget {
  const _ManageCategoriesScreen({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: store,
    title: 'Manage categories',
    builder: (context, _) => _DocumentList(
      query: store.db.collection('categories'),
      empty: 'Create a category to organise your books.',
      header: FilledButton.icon(
        onPressed: () => _open(context, _EditCategoryScreen(store: store)),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      sort: (a, b) => (a.data()['name'] as String? ?? '').compareTo(
        b.data()['name'] as String? ?? '',
      ),
      item: (context, snapshot) {
        final data = snapshot.data();
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(data['name'] as String? ?? snapshot.id),
          subtitle: Text(
            data['active'] == true ? 'Visible in browsing' : 'Hidden',
          ),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () => _open(
            context,
            _EditCategoryScreen(store: store, id: snapshot.id, data: data),
          ),
        );
      },
    ),
  );
}

class _EditCategoryScreen extends StatefulWidget {
  const _EditCategoryScreen({required this.store, this.id, this.data});

  final Store store;
  final String? id;
  final Map<String, dynamic>? data;

  @override
  State<_EditCategoryScreen> createState() => _EditCategoryScreenState();
}

class _EditCategoryScreenState extends State<_EditCategoryScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late bool _active;
  bool _working = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.data?['name'] as String?);
    _active = widget.data?['active'] != false;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _working = true);
    final name = _name.text.trim();
    try {
      await _staffCall(widget.store, 'saveCategory', {
        'id': ?widget.id,
        'name': name,
        'active': _active,
      });
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: widget.store,
    title: widget.id == null ? 'Add category' : 'Edit category',
    builder: (context, _) => _ManagementScroll(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _EditorField(
              label: 'Category name',
              readOnly: widget.id != null && widget.store.onlineDemo,
              controller: _name,
              maxLength: 45,
              validator: (value) => Validate.text(
                value,
                label: 'Category name',
                min: 2,
                max: 45,
                needsLetters: true,
              ),
            ),
            SwitchListTile(
              value: _active,
              onChanged: _working
                  ? null
                  : (value) => setState(() => _active = value),
              contentPadding: EdgeInsets.zero,
              title: const Text('Visible in browsing'),
            ),
            if (_error case final error?) _ManagementError(error),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _working ? null : _save,
              child: Text(_working ? 'Saving…' : 'Save category'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EditorField extends StatelessWidget {
  const _EditorField({
    required this.label,
    required this.controller,
    this.maxLength,
    this.lines = 1,
    this.validator,
    this.keyboardType,
    this.hint,
    this.readOnly = false,
    this.inputFormatters,
  });

  final String label;
  final TextEditingController controller;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final int lines;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final String? hint;
  final bool readOnly;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Semantics(
          label: label,
          child: TextFormField(
            key: ValueKey('book-field-$label'),
            controller: controller,
            readOnly: readOnly,
            keyboardType:
                keyboardType ?? (lines > 1 ? TextInputType.multiline : null),
            textInputAction: lines > 1
                ? TextInputAction.newline
                : TextInputAction.next,
            maxLength: maxLength,
            maxLines: lines,
            validator: validator,
            inputFormatters: inputFormatters,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(counterText: '', hintText: hint),
          ),
        ),
      ],
    ),
  );
}

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, required this.store});

  final Store store;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  Future<Map<String, dynamic>>? _summary;

  Future<void> _refresh() async {
    final next = _staffCall(widget.store, 'adminSummary');
    setState(() {
      _summary = next;
    });
    try {
      await next;
    } catch (_) {
      // The FutureBuilder keeps the error visible and offers a retry.
    }
  }

  Future<void> _openAndRefresh(BuildContext context, Widget page) async {
    await _open(context, page);
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: widget.store,
    title: 'Admin dashboard',
    adminOnly: true,
    builder: (context, _) {
      final store = widget.store;
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            FutureBuilder<Map<String, dynamic>>(
              future: _summary ??= store.call('adminSummary'),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ManagementError(displayError(snapshot.error!)),
                      TextButton(
                        onPressed: _refresh,
                        child: const Text('Try again'),
                      ),
                    ],
                  );
                }
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final stats = snapshot.data!;
                return Column(
                  children: [
                    _Metric('Catalogue titles', '${stats['books'] ?? 0}'),
                    _Metric(
                      store.onlineDemo ? 'Registered profiles' : 'Customers',
                      '${stats['customers'] ?? 0}',
                    ),
                    _Metric('Orders', '${stats['orders'] ?? 0}'),
                    _Metric(
                      'Pending staff applications',
                      '${stats['pendingApplications'] ?? 0}',
                    ),
                    if (stats['deletionRequests'] case final int requests)
                      _Metric('Account deletion requests', '$requests'),
                    _Metric(
                      'Print copies in stock',
                      '${stats['physicalStock'] ?? 0}',
                    ),
                    _Metric(
                      store.demo || store.onlineDemo
                          ? 'Recorded demo sales'
                          : 'Recorded sales',
                      money((stats['sales'] as num? ?? 0).toInt()),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            const Divider(),
            _AdminLink(
              icon: Icons.badge_outlined,
              title: 'Staff applications and access',
              onTap: () => _openAndRefresh(
                context,
                _StaffApplicationsScreen(store: store),
              ),
            ),
            _AdminLink(
              icon: Icons.people_outline,
              title: 'Customers',
              onTap: () =>
                  _openAndRefresh(context, _CustomersScreen(store: store)),
            ),
            _AdminLink(
              icon: Icons.library_books_outlined,
              title: 'Manage catalogue',
              onTap: () =>
                  _openAndRefresh(context, ManageCatalogueScreen(store: store)),
            ),
            _AdminLink(
              icon: Icons.local_shipping_outlined,
              title: 'Orders',
              onTap: () =>
                  _openAndRefresh(context, StaffOrdersScreen(store: store)),
            ),
            _AdminLink(
              icon: Icons.flag_outlined,
              title: 'Reader reports',
              onTap: () =>
                  _openAndRefresh(context, _ReportsScreen(store: store)),
            ),
          ],
        ),
      );
    },
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Text(
      value,
      style: const TextStyle(fontWeight: FontWeight.w800, color: deepGreen),
    ),
  );
}

class _AdminLink extends StatelessWidget {
  const _AdminLink({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(title),
    trailing: const Icon(Icons.chevron_right),
    onTap: onTap,
  );
}

class _StaffApplicationsScreen extends StatelessWidget {
  const _StaffApplicationsScreen({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: store,
    title: 'Staff applications and access',
    adminOnly: true,
    builder: (context, _) => _DocumentList(
      query: store.db.collection('staffApplications'),
      newestFirst: 'submittedAt',
      empty: 'There are no staff applications yet.',
      sort: (a, b) {
        final statusA = a.data()['status'] == 'pending' ? 0 : 1;
        final statusB = b.data()['status'] == 'pending' ? 0 : 1;
        return statusA == statusB
            ? _compareRecent(a.data(), b.data(), 'submittedAt')
            : statusA.compareTo(statusB);
      },
      item: (context, snapshot) {
        final data = snapshot.data();
        final status = data['status'] as String? ?? 'pending';
        final actions = switch (status) {
          'pending' => {'Approve': 'approved', 'Reject': 'rejected'},
          'approved' => {'Suspend': 'suspended', 'Revoke': 'revoked'},
          'suspended' => {'Reinstate': 'approved', 'Revoke': 'revoked'},
          _ => const <String, String>{},
        };
        return _QueueItem(
          key: ValueKey('${snapshot.id}:$status'),
          title: (data['displayName'] as String?)?.trim().isNotEmpty == true
              ? data['displayName'] as String
              : 'Staff applicant',
          status: status == 'pending'
              ? 'Pending approval'
              : _capitalize(status),
          details: [
            if (data['email'] case final String email) email,
            if (data['motivation'] case final String motivation) motivation,
          ],
          actions: actions,
          onAction: (status) => _staffCall(store, 'setStaffStatus', {
            'uid': snapshot.id,
            'status': status,
          }),
        );
      },
    ),
  );
}

class StaffOrdersScreen extends StatelessWidget {
  const StaffOrdersScreen({super.key, required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: store,
    title: 'Manage orders',
    builder: (context, role) => _DocumentList(
      query: role == 'admin'
          ? store.db.collection('orders')
          : store.db
                .collection('orders')
                .where('kind', whereIn: ['print', 'preloved']),
      empty: 'New orders will appear here.',
      newestFirst: 'createdAt',
      sort: (a, b) => _compareRecent(a.data(), b.data(), 'createdAt'),
      item: (context, snapshot) {
        final data = snapshot.data();
        final status = data['status'] as String? ?? 'pending';
        final isPrint = data['kind'] == 'print' || data['kind'] == 'preloved';
        final items = (data['items'] as List? ?? const []).whereType<Map>().map(
          (item) => '${item['title']} × ${item['quantity']}',
        );
        final delivery = data['deliveryAddress'] as Map?;
        final actions = !isPrint
            ? const <String, String>{}
            : switch (status) {
                'pending' => {
                  'Confirm': 'confirmed',
                  'Cancel order': 'cancelled',
                },
                'confirmed' => {
                  'Start processing': 'processing',
                  'Cancel order': 'cancelled',
                },
                'processing' => {
                  'Mark shipped': 'shipped',
                  'Cancel order': 'cancelled',
                },
                'shipped' => {'Mark delivered': 'delivered'},
                _ => const <String, String>{},
              };
        return _QueueItem(
          key: ValueKey('${snapshot.id}:$status'),
          title:
              '${data['kind'] == 'preloved'
                  ? 'Pre-loved order'
                  : isPrint
                  ? 'Print order'
                  : 'E-book order'} · ${money((data['total'] as num? ?? 0).toInt())}',
          status: _capitalize(status),
          details: [
            if (data['payment'] != null) paymentSummary(data),
            ...items,
            if (data['coupon'] case final String code)
              'Code $code${(data['discount'] as num? ?? 0) > 0 ? ' · −${money((data['discount'] as num).toInt())}' : ''}',
            if (data['gift'] case final String gift) 'Add gift: $gift',
            if (delivery?['name'] case final String name) name,
            if (delivery?['phone'] case final String phone) phone,
            if (delivery?['address'] case final String address) address,
            'Order ${snapshot.id}',
          ],
          actions: actions,
          onAction: (status) => _staffCall(store, 'setOrderStatus', {
            'orderId': snapshot.id,
            'status': status,
          }),
        );
      },
    ),
  );
}

class _ReportsScreen extends StatelessWidget {
  const _ReportsScreen({required this.store});

  final Store store;

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: store,
    title: 'Reader reports',
    adminOnly: true,
    builder: (context, _) => _DocumentList(
      query: store.db.collection('reports'),
      empty: 'There are no reader reports yet.',
      newestFirst: 'createdAt',
      sort: (a, b) => _compareRecent(a.data(), b.data(), 'createdAt'),
      item: (context, snapshot) {
        final data = snapshot.data();
        final status = data['status'] as String? ?? 'open';
        return _QueueItem(
          key: ValueKey('${snapshot.id}:$status'),
          title: data['reason'] as String? ?? 'AI response report',
          status: _capitalize(status),
          details: [if (data['text'] case final String text) text],
          actions: status == 'open'
              ? const {'Mark resolved': 'resolved'}
              : const {},
          onAction: (_) =>
              _staffCall(store, 'resolveReport', {'reportId': snapshot.id}),
        );
      },
    ),
  );
}

class _CustomersScreen extends StatefulWidget {
  const _CustomersScreen({required this.store});

  final Store store;

  @override
  State<_CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<_CustomersScreen> {
  final _customers = <Map<String, dynamic>>[];
  bool _loaded = false;
  bool _loading = false;
  String? _nextPageToken;
  String? _error;

  Future<void> _load({bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await _staffCall(widget.store, 'adminCustomers', {
        if (more && _nextPageToken != null) 'pageToken': _nextPageToken,
      });
      if (!mounted) return;
      final customers = (response['customers'] as List? ?? const [])
          .whereType<Map>()
          .map(Map<String, dynamic>.from)
          .where((account) => account['role'] == 'customer');
      setState(() {
        if (!more) _customers.clear();
        _customers.addAll(customers);
        _nextPageToken = response['nextPageToken'] as String?;
      });
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loaded = true;
        });
      }
    }
  }

  Future<Map<String, dynamic>> _update(
    Map<String, dynamic> customer,
    String status,
  ) async {
    final suspended = status == 'suspended';
    final result = await _staffCall(widget.store, 'setCustomerSuspended', {
      'uid': customer['uid'],
      'suspended': suspended,
    });
    if (mounted) setState(() => customer['suspended'] = suspended);
    return result;
  }

  @override
  Widget build(BuildContext context) => _ManagementPage(
    store: widget.store,
    title: 'Customers',
    adminOnly: true,
    builder: (context, _) {
      if (!_loaded && !_loading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_loaded && !_loading) _load();
        });
      }
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          if (_error case final error?) ...[
            _ManagementError(error),
            TextButton(onPressed: _load, child: const Text('Try again')),
          ],
          if (_loaded && _error == null && _customers.isEmpty)
            const Text('Customer accounts will appear here.'),
          ..._customers.map((customer) {
            final suspended = customer['suspended'] == true;
            return _QueueItem(
              key: ValueKey('${customer['uid']}:$suspended'),
              title:
                  (customer['displayName'] as String?)?.trim().isNotEmpty ==
                      true
                  ? customer['displayName'] as String
                  : 'Customer',
              status: suspended ? 'Suspended' : 'Active',
              details: [if (customer['email'] case final String email) email],
              actions: suspended
                  ? const {'Restore access': 'active'}
                  : const {'Suspend': 'suspended'},
              onAction: (status) => _update(customer, status),
            );
          }),
          if (!_loading && _nextPageToken != null)
            TextButton(
              onPressed: () => _load(more: true),
              child: const Text('Load more'),
            ),
          if (_loading) const LinearProgressIndicator(),
        ],
      );
    },
  );
}

class _QueueItem extends StatefulWidget {
  const _QueueItem({
    super.key,
    required this.title,
    required this.status,
    required this.details,
    required this.actions,
    required this.onAction,
  });

  final String title;
  final String status;
  final List<String> details;
  final Map<String, String> actions;
  final Future<Map<String, dynamic>> Function(String) onAction;

  @override
  State<_QueueItem> createState() => _QueueItemState();
}

class _QueueItemState extends State<_QueueItem> {
  bool _waiting = false;

  Future<void> _run(String label, String status) async {
    if (const {
      'rejected',
      'suspended',
      'revoked',
      'cancelled',
    }.contains(status)) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$label?'),
          content: Text(widget.title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Go back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(label),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
    }
    setState(() => _waiting = true);
    try {
      await widget.onAction(status);
    } catch (error) {
      if (mounted) _notice(context, displayError(error));
    } finally {
      if (mounted) setState(() => _waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(0, 12, 0, 10),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.title,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 3),
        Text(
          widget.status,
          style: const TextStyle(color: deepGreen, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (final detail in widget.details.where(
          (detail) => detail.isNotEmpty,
        ))
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(detail, style: const TextStyle(color: muted)),
          ),
        if (widget.actions.isNotEmpty)
          Wrap(
            spacing: 10,
            children: widget.actions.entries
                .map(
                  (action) => TextButton(
                    onPressed: _waiting
                        ? null
                        : () => _run(action.key, action.value),
                    child: Text(action.key),
                  ),
                )
                .toList(),
          ),
        if (_waiting) const LinearProgressIndicator(),
      ],
    ),
  );
}

class _ManagementPage extends StatelessWidget {
  const _ManagementPage({
    required this.store,
    required this.title,
    required this.builder,
    this.adminOnly = false,
  });

  final Store store;
  final String title;
  final Widget Function(BuildContext, String) builder;
  final bool adminOnly;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      top: false,
      child: StreamBuilder<User?>(
        stream: store.auth.authStateChanges(),
        initialData: store.auth.currentUser,
        builder: (context, session) {
          final user = session.data;
          if (user == null) {
            return const _PageMessage(
              'Log in as an approved staff member to continue.',
            );
          }
          return StreamBuilder<String>(
            stream: store.role(user.uid),
            builder: (context, access) {
              if (access.hasError) {
                return _PageMessage(displayError(access.error!));
              }
              final role = access.data;
              if (role == null) return const LinearProgressIndicator();
              if (role != 'admin' && (adminOnly || role != 'staff')) {
                return _PageMessage(
                  adminOnly
                      ? 'This page is available to the administrator.'
                      : 'Catalogue and order tools require staff approval.',
                );
              }
              return _AuthorizedBody(
                key: ValueKey('${user.uid}:$role'),
                user: user,
                role: role,
                builder: builder,
              );
            },
          );
        },
      ),
    ),
  );
}

class _AuthorizedBody extends StatefulWidget {
  const _AuthorizedBody({
    super.key,
    required this.user,
    required this.role,
    required this.builder,
  });

  final User user;
  final String role;
  final Widget Function(BuildContext, String) builder;

  @override
  State<_AuthorizedBody> createState() => _AuthorizedBodyState();
}

class _AuthorizedBodyState extends State<_AuthorizedBody> {
  late Future<String?> _token;

  @override
  void initState() {
    super.initState();
    _token = widget.user.getIdToken(true);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: _token,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _PageMessage(
          displayError(snapshot.error!),
          retry: () => setState(() {
            _token = widget.user.getIdToken(true);
          }),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      return widget.builder(context, widget.role);
    },
  );
}

class _ManagementScroll extends StatelessWidget {
  const _ManagementScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: child,
      ),
    ),
  );
}

class _DocumentList extends StatefulWidget {
  const _DocumentList({
    required this.query,
    required this.empty,
    required this.item,
    this.header,
    this.sort,
    this.newestFirst,
  });

  final Query<Map<String, dynamic>> query;

  /// When set, the list is ordered by this timestamp on the server and loads
  /// [_DocumentListState._page] documents at a time.
  final String? newestFirst;
  final String empty;
  final Widget? header;
  final Comparator<QueryDocumentSnapshot<Map<String, dynamic>>>? sort;
  final Widget Function(
    BuildContext,
    QueryDocumentSnapshot<Map<String, dynamic>>,
  )
  item;

  @override
  State<_DocumentList> createState() => _DocumentListState();
}

class _DocumentListState extends State<_DocumentList> {
  static const _page = 25;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  int _limit = _page;

  Stream<QuerySnapshot<Map<String, dynamic>>> _open() {
    final field = widget.newestFirst;
    return field == null
        ? widget.query.snapshots()
        : widget.query
              .orderBy(field, descending: true)
              .limit(_limit)
              .snapshots();
  }

  @override
  void initState() {
    super.initState();
    _stream = _open();
  }

  @override
  void didUpdateWidget(covariant _DocumentList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      _limit = _page;
      _stream = _open();
    }
  }

  void _more() => setState(() {
    _limit += _page;
    _stream = _open();
  });

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          final docs = snapshot.data?.docs.toList() ?? [];
          if (widget.sort case final sort?) docs.sort(sort);
          return CustomScrollView(
            slivers: [
              if (widget.header case final header?)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  sliver: SliverToBoxAdapter(child: header),
                ),
              if (snapshot.hasError)
                SliverToBoxAdapter(
                  child: _PageMessage(
                    displayError(snapshot.error!),
                    retry: () => setState(() => _stream = _open()),
                  ),
                )
              else if (!snapshot.hasData)
                const SliverToBoxAdapter(child: LinearProgressIndicator())
              else if (docs.isEmpty)
                SliverToBoxAdapter(child: _PageMessage(widget.empty))
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverList.builder(
                    itemCount: docs.length,
                    itemBuilder: (context, index) =>
                        widget.item(context, docs[index]),
                  ),
                ),
              if (widget.newestFirst != null && docs.length >= _limit)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    child: OutlinedButton(
                      onPressed: _more,
                      child: const Text('Show more'),
                    ),
                  ),
                ),
            ],
          );
        },
      );
}

class _PageMessage extends StatelessWidget {
  const _PageMessage(this.message, {this.retry});

  final String message;
  final VoidCallback? retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        if (retry != null)
          TextButton(onPressed: retry, child: const Text('Try again')),
      ],
    ),
  );
}

class _ManagementError extends StatelessWidget {
  const _ManagementError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

Future<Map<String, dynamic>> _staffCall(
  Store store,
  String name, [
  Map<String, dynamic> args = const {},
]) async {
  await store.auth.currentUser?.getIdToken(true);
  return store.call(name, args);
}

Future<void> _open(BuildContext context, Widget page) =>
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

String _capitalize(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

void _notice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

String _takaText(Object? price) =>
    price is num ? (price / 100).toStringAsFixed(price % 100 == 0 ? 0 : 2) : '';

int? _parseTaka(String value) {
  final text = value.trim();
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  final price =
      int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  return price > 0 ? price : null;
}

String? _priceError(String? value) =>
    (value ?? '').trim().isEmpty || _parseTaka(value!) != null
    ? null
    : 'Enter a price greater than zero.';

int _compareRecent(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
  String field,
) {
  final first = (a[field] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
  final second = (b[field] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
  return second.compareTo(first);
}
