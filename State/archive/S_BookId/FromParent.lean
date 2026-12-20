import State.archive.S_BookId.State
import State.archive.S_Initial.State

namespace State.archive.S_BookId


def migrate (before : State.archive.S_Initial.SurfaceState) (after : SurfaceState) : Prop :=
    after.books = before.books.mapIdx (fun i book => { id := i + 1, title := book.title }) ∧
    after.nextId = before.books.length + 1

end State.archive.S_BookId
