import Config.PddConfig
import PddHttpProfile.Include

PddHttp.include_openapi_spec Bookshelf.Config.http_config PddHttp.spec_recommended where
    theorem test_theorem (a : Nat) : a > 0 → a + 1 > 0
