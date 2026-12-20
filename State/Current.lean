import State.archive.S_BookId.State

namespace State

abbrev SurfaceState := State.archive.S_BookId.SurfaceState
abbrev DurableSurfaceState := State.archive.S_BookId.DurableSurfaceState
abbrev durableSurfaceState := State.archive.S_BookId.durableSurfaceState

export State.archive.S_BookId (Book BookshelfState invariant)

end State
