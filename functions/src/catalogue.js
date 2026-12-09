const { db, bucket, stamp, callable, HttpsError, text, id, integer, oneOf, bool, requireRole, audit } = require('./common');
const { hash, normalized, categoryId, imageExtension, utf8Book } = require('./domain');

const price = (value, name) => value == null ? null : integer(value, name, 1, 100000000);

async function finalizeUpload(actor, bookId, upload, kind) {
  if (upload == null || upload === '') return null;
  const match = typeof upload === 'string' && /^staging\/([\w-]+)\/([\w-]+)\/([\w.-]+)$/u.exec(upload);
  if (!match || match[1] !== actor.uid || match[2] !== bookId || ['.', '..'].includes(match[3])) {
    throw new HttpsError('invalid-argument', 'Choose a file staged for this book and account.');
  }
  const storage = bucket();
  const source = storage.file(upload);
  let metadata;
  try {
    [metadata] = await source.getMetadata();
  } catch (error) {
    if (error.code === 404) throw new HttpsError('not-found', 'Uploaded file could not be found.');
    throw error;
  }
  const max = kind === 'cover' ? 5 * 1024 ** 2 : 400000;
  if (!Number.isSafeInteger(Number(metadata.size)) || Number(metadata.size) < 1 || Number(metadata.size) > max) {
    throw new HttpsError('invalid-argument', 'The uploaded file is too large or empty.');
  }
  const [bytes] = await storage.file(upload, { generation: metadata.generation }).download();
  const version = hash(bytes);
  let contentType = metadata.contentType;
  let path;
  if (kind === 'cover') {
    const extension = imageExtension(bytes, contentType);
    if (!extension) throw new HttpsError('invalid-argument', 'Choose a PNG, JPEG or WebP cover.');
    path = `covers/${bookId}/${version}.${extension}`;
  } else {
    try {
      if (contentType !== 'text/plain') throw new Error('Invalid media type.');
      utf8Book(bytes);
    } catch {
      throw new HttpsError('invalid-argument', 'Upload a readable UTF-8 text file.');
    }
    contentType = 'text/plain';
    path = `protectedBooks/${bookId}/${version}.txt`;
  }
  await storage.file(path).save(bytes, { resumable: false, metadata: { contentType, cacheControl: kind === 'cover' ? 'private, max-age=300' : 'private, no-store' } });
  return { version, path };
}

function assertPublishable(book, edition) {
  if (!book.title || !book.author || !book.description || !book.rights || !book.genres?.length) {
    throw new HttpsError('failed-precondition', 'Add the title, author, description, rights and a genre before publishing.');
  }
  if (book.printPrice == null && book.ebookPrice == null) {
    throw new HttpsError('failed-precondition', 'Provide at least one priced edition.');
  }
  if (book.ebookPrice != null && !edition?.path) {
    throw new HttpsError('failed-precondition', 'Upload an e-book file before publishing the digital edition.');
  }
}

const saveBook = callable(async (data, actor) => {
  await requireRole(actor, null, 'staff');
  const bookId = id(data.bookId, 'book ID');
  const title = text(data.title, 'Title', 180);
  const author = text(data.author, 'Author', 160);
  const rights = text(data.rights, 'Publication rights', 1000);
  const alias = text(data.alias, 'Alternative title', 180, { optional: true });
  if (!Array.isArray(data.genres) || data.genres.length > 10) throw new HttpsError('invalid-argument', 'Choose up to 10 genres.');
  const genres = [...new Map(data.genres.map((genre) => {
    const name = text(genre, 'Genre', 60);
    return [categoryId(name), name];
  })).values()];
  const printPrice = price(data.printPrice, 'Print price');
  const ebookPrice = price(data.ebookPrice, 'E-book price');
  const printStock = integer(data.printStock ?? 0, 'Print stock', 0, 100000);
  if (printPrice == null && printStock !== 0) throw new HttpsError('invalid-argument', 'Set a print price before stocking this book.');
  const publish = bool(data.publish, 'Publish now', false);
  const book = {
    title, alias, author, rights, printPrice, ebookPrice, printStock, genres,
    description: text(data.description, 'Description', 5000),
    authorBio: text(data.authorBio, 'Author biography', 2500, { optional: true }),
    language: oneOf(data.language, 'language', ['Bangla', 'English']),
    normalizedTitle: normalized(title), normalizedAuthor: normalized(author), normalizedAlias: normalized(alias),
  };
  const [cover, ebook] = await Promise.all([
    finalizeUpload(actor, bookId, data.coverUpload, 'cover'),
    finalizeUpload(actor, bookId, data.ebookUpload, 'ebook'),
  ]);
  const bookRef = db.doc(`books/${bookId}`);
  const editionRef = db.doc(`editions/${bookId}`);
  const inventoryRef = db.doc(`inventory/${bookId}`);
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx, 'staff');
    const nameRefs = genres.map((name) => db.doc(`categoryNames/${categoryId(name)}`));
    const [oldBook, oldEdition, inventory, ...nameRecords] = await tx.getAll(bookRef, editionRef, inventoryRef, ...nameRefs);
    const ids = [...new Set(nameRecords.map((record, index) => record.get('categoryId') ?? categoryId(genres[index])))];
    const categoryRefs = ids.map((key) => db.doc(`categories/${key}`));
    const categories = categoryRefs.length ? await tx.getAll(...categoryRefs) : [];
    const canonicalGenres = categories.map((category) => category.get('name') ?? genres.find((name) => categoryId(name) === category.id));
    const current = oldBook.data() ?? {};
    // Leave the excerpt permission unchanged unless the editor sends it. A new file starts disabled.
    const previousAssistant = oldEdition.get('assistantAllowed') === true;
    const assistantAllowed = data.assistantAllowed === undefined
      ? (ebook ? false : previousAssistant)
      : bool(data.assistantAllowed, 'Assistant excerpts');
    const edition = ebook
      ? { ...ebook, assistantAllowed }
      : oldEdition.exists ? { ...oldEdition.data(), assistantAllowed } : undefined;
    const status = publish ? 'published' : current.status ?? 'draft';
    if (status === 'published') assertPublishable(book, edition);
    const version = (inventory.get('revision') ?? 0) + 1;
    if (inventory.exists && printStock !== inventory.get('stock') && data.expectedPrintStock !== inventory.get('stock')) {
      throw new HttpsError('aborted', 'Print stock changed. Reopen this book and try again.');
    }
    // Sales change stock but not updatedAt, so this catches another editor's save.
    if (oldBook.exists && data.expectedUpdatedAt != null && data.expectedUpdatedAt !== current.updatedAt?.toMillis?.()) {
      throw new HttpsError('aborted', 'Someone else changed this book. Reopen it before saving.');
    }
    const publishedAt = status === 'published' && current.status !== 'published' ? stamp() : current.publishedAt ?? null;
    tx.set(bookRef, {
      ...book, genres: canonicalGenres, categoryIds: ids, status, publishedAt, coverPath: cover?.path ?? current.coverPath ?? null,
      authorAlias: data.authorAlias === undefined ? current.authorAlias ?? '' : text(data.authorAlias, 'Alternative author name', 160, { optional: true }),
      readingGuide: data.readingGuide === undefined ? current.readingGuide ?? '' : text(data.readingGuide, 'Reading guide', 800, { optional: true }),
      hasEbook: ebookPrice != null && Boolean(edition?.path),
      assistantAllowed: edition?.assistantAllowed === true,
      featured: current.featured ?? false, popular: current.popular ?? false,
      createdAt: current.createdAt ?? stamp(), updatedAt: stamp(),
    });
    tx.set(inventoryRef, { stock: printStock, revision: version, updatedAt: stamp() });
    if (ebook || (edition && assistantAllowed !== previousAssistant)) tx.set(editionRef, { ...edition, updatedAt: stamp() });
    for (const [index, category] of categories.entries()) {
      if (!category.exists) tx.create(categoryRefs[index], { name: canonicalGenres[index], active: true, createdAt: stamp(), updatedAt: stamp() });
    }
    for (const [index, record] of nameRecords.entries()) {
      if (!record.exists) tx.create(nameRefs[index], { categoryId: categoryId(genres[index]) });
    }
    audit(tx, actor, publish ? 'book-publish' : 'book-save', bookId, { previousStock: inventory.get('stock') ?? 0, printStock, status });
    return { bookId, status };
  });
});

const setBookStatus = callable(async (data, actor) => {
  const bookId = id(data.bookId, 'book ID');
  const status = oneOf(data.status, 'book status', ['published', 'draft', 'archived']);
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx, 'staff');
    const ref = db.doc(`books/${bookId}`);
    const [book, edition] = await tx.getAll(ref, db.doc(`editions/${bookId}`));
    if (!book.exists) throw new HttpsError('not-found', 'Book was not found.');
    if (status === 'published') assertPublishable(book.data(), edition.data());
    if (book.get('status') === status) return { bookId, status };
    tx.update(ref, { status, updatedAt: stamp(), ...(status === 'published' ? { publishedAt: stamp() } : {}) });
    audit(tx, actor, 'book-status', bookId, { from: book.get('status'), status });
    return { bookId, status };
  });
});

const saveCategory = callable(async (data, actor) => {
  const name = text(data.name, 'Category name', 60);
  const key = data.id ? id(data.id, 'category ID') : categoryId(name);
  const active = bool(data.active, 'Active', true);
  return db.runTransaction(async (tx) => {
    await requireRole(actor, tx, 'staff');
    const ref = db.doc(`categories/${key}`);
    const nameRef = db.doc(`categoryNames/${categoryId(name)}`);
    const [existing, binding] = await tx.getAll(ref, nameRef);
    const implicitCategory = key === nameRef.id ? existing : await tx.get(db.doc(`categories/${nameRef.id}`));
    if ((binding.exists && binding.get('categoryId') !== key) || (implicitCategory.exists && implicitCategory.id !== key)) {
      throw new HttpsError('already-exists', 'This category name is already in use.');
    }
    const previous = existing.get('name');
    const affected = previous && previous !== name ? await tx.get(db.collection('books').where('categoryIds', 'array-contains', key)) : null;
    // Keep the category ID stable across display-name changes.
    tx.set(ref, { name, active, updatedAt: stamp(), createdAt: existing.get('createdAt') ?? stamp() });
    tx.set(nameRef, { categoryId: key });
    if (previous && categoryId(previous) !== nameRef.id) tx.set(db.doc(`categoryNames/${categoryId(previous)}`), { categoryId: key });
    for (const book of affected?.docs ?? []) {
      const names = book.get('genres').map((genre) => normalized(genre) === normalized(previous) ? name : genre);
      tx.update(book.ref, { genres: [...new Set(names)], updatedAt: stamp() });
    }
    audit(tx, actor, 'category-save', key, { active });
    return { id: key };
  });
});

module.exports = { saveBook, setBookStatus, saveCategory };
