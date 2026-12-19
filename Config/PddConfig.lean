def pdd_config : PddCore.Config where
    llm_generated := "LLMGenerated"
    spec := "Spec"
    -- <: 各種ファイルパスなど検査やコード生成に必要な情報はここに書く

def pdd_persist_config : PddPersist.Config where
    state := "State.BookshelfState"
    drivers := [PddPersistSqlite.driver, PddPersistFilesystem.driver]

def pdd_persist_sqlite_config : PddPersistSqlite.Config

def http_config : PddHttp.Config where
    openapi_spec := "api/openapi.yaml"
