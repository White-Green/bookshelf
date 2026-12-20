import Config.PddConfig
import PddHttpProfile.Include
import PddPersistSQLite.Driver.Protocol

namespace Bookshelf.Spec

def findBook (s : State.BookshelfState) (bookId : Nat) : Option State.Book :=
    s.books.find? (fun book => book.id == bookId)

end Bookshelf.Spec

PddHttp.include_openapi_spec Bookshelf.Config.http_config PddHttp.spec_recommended where
    theorem test_theorem (a : Nat) : a > 0 → a + 1 > 0

namespace Bookshelf.Spec
open PddHttp.Generated

abbrev Startup (model : PddHttp.Shared Input Surface PddPersistSQLite.Service.Effect Properties.Reply) :=
    model.StartsAt PddPersistSQLite.Service.storeProtocol PddPersistSQLite.emptyDatabase
        { books := [], nextId := 1 }

end Bookshelf.Spec
