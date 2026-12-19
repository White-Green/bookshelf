-- <: DBを読み書きするためにはpersistのセットアップをここでする必要があるがどうするのがよいだろう
def main (args : List String) : IO UInt32 := PddHttp.EntryPoint.run Bookshelf.Config.config args
