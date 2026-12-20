import Spec.Spec
import PddPersistSQLite.Setup

namespace Bookshelf
open PddHttp.Generated

def serve {model : PddHttp.Shared Input Surface PddPersistSQLite.Service.Effect Properties.Reply}
    (app : SharedApplication model) (startup : Spec.Startup model) (args : List String) :
    IO UInt32 := do
    let path := (← IO.getEnv "PDD_BOOKSHELF_DB").getD "bookshelf.sqlite3"
    PddPersistSQLite.withStore (cfg := Config.pdd_persist_config) (.head _) path
        { sqlite := Config.pdd_persist_sqlite_config } (fun handler =>
            PddHttp.EntryPoint.runShared app
                (startup.same ▸ handler.mapFailure fun failure => reprStr failure.kind)) args

end Bookshelf
