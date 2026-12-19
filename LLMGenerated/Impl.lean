import Spec.Spec

def Bookshelf.handle : PddHttp.Generated.HttpServer.RuntimeProgram
  | .health => .pure (.ok {response := .noContent})
