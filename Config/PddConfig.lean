import PddHttpProfile.Config
import PddPersistSQLite.Driver
import PddPersistFilesystem.Driver
import State.Current

namespace Bookshelf.Config

def pdd_config : PddCore.Config where
    llm_generated := "LLMGenerated"
    spec := "Spec"

def pdd_persist_config : PddPersist.Config where
    state := State.BookshelfState
    invariant := State.invariant
    drivers := [PddPersistSqlite.driver, PddPersistFilesystem.driver]

def pdd_persist_sqlite_config : PddPersistSqlite.Config := {}

def http_config : PddHttp.Config where
    openapi_spec := "api/openapi.yaml"
    state := some pdd_persist_config.state
    invariant := pdd_persist_config.invariant

end Bookshelf.Config
