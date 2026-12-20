

namespace State.archive.S_BookCover
structure Book where
    id : Nat
    title : String
    coverUrl : Option String

structure BookshelfState where
    books : List Book
    nextId : Nat

abbrev SurfaceState := BookshelfState

def invariant (s : SurfaceState) : Prop :=
    0 < s.nextId ∧ (s.books.map (·.id)).Nodup ∧
    ∀ book ∈ s.books, 0 < book.id ∧ book.id < s.nextId

abbrev DurableSurfaceState := SurfaceState
def durableSurfaceState (s : SurfaceState) := s

end State.archive.S_BookCover
