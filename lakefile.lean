import Lake
open Lake DSL

package bookshelf where

require pdd from git "https://github.com/White-Green/prover-driven-toolkit"

-- <: こんな感じでarchiveを読み込めてほしい
-- <: 状態遷移の証明のため
PddPersist.load_archives Config.pdd_persist_config

lean_exe HttpApp where
    root := `Entrypoint.Http

lean_exe Migrate where
    root := `Entrypoint.Migrate

-- <: こんな感じで pdd.ciとかのツール系が使えるようになってほしい
PddCore.load_tools
