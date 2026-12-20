import State.Current
import State.archive.S_BookId.State

namespace Bookshelf

abbrev LegacyState := State.archive.S_BookId.SurfaceState

def migrateBook (book : State.archive.S_BookId.Book) : State.Book :=
  { id := book.id, title := book.title, coverUrl := none }

def migrateState (state : LegacyState) : State.SurfaceState :=
  { books := state.books.map migrateBook, nextId := state.nextId }

end Bookshelf
