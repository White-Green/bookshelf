

namespace State.archive.S_BookId
structure Book where
    id : Nat
    title : String

structure BookshelfState where
    books : List Book
    nextId : Nat

abbrev SurfaceState := BookshelfState
abbrev DurableSurfaceState := SurfaceState
def durableSurfaceState (s : SurfaceState) := s

end State.archive.S_BookId
