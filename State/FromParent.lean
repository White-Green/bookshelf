import State.State
import State.archive.S_Initial.State

def migrate (before : State.archive.S_Initial.SurfaceState) (after : SurfaceState) : Prop :=
    after.books = before.books.mapIdx (fun i book => { id := i + 1, title := book.title }) ∧
    after.nextId = before.books.length + 1
