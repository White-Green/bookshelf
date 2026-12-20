import State.archive.S_BookCover.State

namespace State

abbrev SurfaceState := State.archive.S_BookCover.SurfaceState
abbrev DurableSurfaceState := State.archive.S_BookCover.DurableSurfaceState
abbrev durableSurfaceState := State.archive.S_BookCover.durableSurfaceState

export State.archive.S_BookCover (Book BookshelfState invariant)

end State
