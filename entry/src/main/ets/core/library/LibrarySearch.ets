import { BookItem } from './BookItem';
import { ReadingBookmark } from './ReadingBookmark';
import { ReadingNoteRecord } from '../reading/ReadingNoteModels';
import { TextDocument } from './TextDocument';
import { TextSearch } from './TextSearch';

export interface LibraryHit {
  bookId: string;
  bookTitle: string;
  kind: 'title' | 'author' | 'note' | 'bookmark' | 'text';
  offset: number;
  chapter: string;
  snippet: string;
}

export interface LibrarySearchResult {
  hits: LibraryHit[];
  scanned: number;
  truncated: boolean;
}

export const LIBRARY_SEARCH_MAX_HITS: number = 120;
export const LIBRARY_SEARCH_MAX_BOOKS: number = 40;

/** Cross-book search over metadata, notes, bookmarks and (optionally) full text. */
export async function searchLibrary(books: BookItem[], notes: ReadingNoteRecord[],
  bookmarks: ReadingBookmark[], query: string, includeText: boolean,
  readBook: (id: string) => Promise<TextDocument>,
  cancelled: () => boolean = () => false): Promise<LibrarySearchResult> {
  const keyword = query.trim();
  if (!keyword || keyword.length > 100) { return { hits: [], scanned: 0, truncated: false }; }
  const folded = TextSearch.fold(keyword);
  const hits: LibraryHit[] = [];
  const push = (hit: LibraryHit): void => { if (hits.length < LIBRARY_SEARCH_MAX_HITS) { hits.push(hit); } };
  for (const book of books) {
    if (cancelled() || hits.length >= LIBRARY_SEARCH_MAX_HITS) { break; }
    if (TextSearch.fold(book.title).includes(folded)) {
      push({ bookId: book.id, bookTitle: book.title, kind: 'title', offset: 0, chapter: '', snippet: book.title });
    }
    if (TextSearch.fold(book.author).includes(folded)) {
      push({ bookId: book.id, bookTitle: book.title, kind: 'author', offset: 0, chapter: '', snippet: book.author });
    }
  }
  for (const note of notes) {
    if (cancelled() || hits.length >= LIBRARY_SEARCH_MAX_HITS) { break; }
    const bookTitle = books.find((book: BookItem) => book.id === note.bookId)?.title ?? note.bookTitle;
    if (TextSearch.fold(`${note.excerpt} ${note.note}`).includes(folded)) {
      push({ bookId: note.bookId, bookTitle: bookTitle, kind: 'note', offset: note.offset,
        chapter: note.chapter, snippet: note.note || note.excerpt });
    }
  }
  for (const mark of bookmarks) {
    if (cancelled() || hits.length >= LIBRARY_SEARCH_MAX_HITS) { break; }
    const bookTitle = books.find((book: BookItem) => book.id === mark.bookId)?.title ?? '';
    if (TextSearch.fold(mark.excerpt).includes(folded)) {
      push({ bookId: mark.bookId, bookTitle: bookTitle, kind: 'bookmark', offset: mark.offset,
        chapter: mark.chapter, snippet: mark.excerpt });
    }
  }
  let scanned = 0;
  if (includeText) {
    for (const book of books) {
      if (cancelled() || hits.length >= LIBRARY_SEARCH_MAX_HITS || scanned >= LIBRARY_SEARCH_MAX_BOOKS) { break; }
      try {
        const document = await readBook(book.id);
        scanned++;
        const matches = await TextSearch.find(document, keyword, cancelled);
        for (const match of matches.slice(0, 6)) {
          push({ bookId: book.id, bookTitle: book.title, kind: 'text', offset: match.offset,
            chapter: match.chapter, snippet: `${match.before}${match.match}${match.after}` });
          if (hits.length >= LIBRARY_SEARCH_MAX_HITS) { break; }
        }
      } catch (_) {
        // A damaged or unavailable book file must not abort the whole-library search.
      }
    }
  }
  return { hits: hits, scanned: scanned, truncated: hits.length >= LIBRARY_SEARCH_MAX_HITS || scanned >= LIBRARY_SEARCH_MAX_BOOKS };
}
