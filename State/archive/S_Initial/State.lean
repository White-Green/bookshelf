

namespace State.archive.S_Initial
structure Book where
    title : String

structure BookshelfState where
    books : List Book

abbrev SurfaceState := BookshelfState
abbrev DurableSurfaceState := SurfaceState
def durableSurfaceState (s : SurfaceState) := s

end State.archive.S_Initial
