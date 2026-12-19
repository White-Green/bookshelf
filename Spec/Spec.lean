import Config.PddConfig
import PddHttpProfile.Include

namespace Bookshelf.Spec

def Valid (s : State.BookshelfState) : Prop :=
    0 < s.nextId ∧ (s.books.map (·.id)).Nodup ∧
    ∀ book ∈ s.books, 0 < book.id ∧ book.id < s.nextId

def findBook (s : State.BookshelfState) (bookId : Nat) : Option State.Book :=
    s.books.find? (fun book => book.id == bookId)

end Bookshelf.Spec

PddHttp.include_openapi_spec Bookshelf.Config.http_config PddHttp.spec_recommended where
    theorem test_theorem (a : Nat) : a > 0 → a + 1 > 0
