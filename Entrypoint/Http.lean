import LLMGenerated.Proof

def main (args : List String) : IO UInt32 := PddHttp.EntryPoint.run Bookshelf.app args
