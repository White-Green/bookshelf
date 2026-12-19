def main (args : List String) : IO UInt32 := PddPersist.Migrate.run Bookshelf.Config.persist_config args
