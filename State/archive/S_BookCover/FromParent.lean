import State.archive.S_BookCover.State
import State.archive.S_BookId.State

namespace State.archive.S_BookCover


def migrate (before : State.archive.S_BookId.SurfaceState) (after : SurfaceState) : Prop :=
    after.books = before.books.map (fun b => { id := b.id, title := b.title, coverUrl := none }) ∧
    after.nextId = before.nextId

end State.archive.S_BookCover
