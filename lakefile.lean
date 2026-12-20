import Lake
open Lake DSL

package bookshelf where

require pdd_toolkit from git
    "https://github.com/White-Green/prover-driven-toolkit.git" @ "316dba8aed4c0964f651cfaa4dd21a055aa48425"

input_file openapi where
    path := "api/openapi.yaml"

lean_lib Bookshelf where
    globs := #[.one `Bookshelf, .submodules `State,
        .submodules `Config, .submodules `Spec, .submodules `LLMGenerated, .one `Entrypoint.Migrate]
    needs := #[openapi]

lean_exe PddProjectTool where
    root := `PddTool
    supportInterpreter := true

@[default_target]
lean_exe HttpApp where
    root := `Entrypoint.Http

@[test_driver]
script tests do
    let build ← IO.Process.spawn { cmd := "lake", args := #["build", "HttpApp"] }
    let code ← build.wait
    if code != 0 then return code
    let ws ← getWorkspace
    let some http := ws.findPackageByName? `pdd_http | error "missing pdd_http"
    let probe := http.dir / "templates" / "http" / "tests" / "Http.lean"
    let child ← IO.Process.spawn {
        cmd := ws.lakeEnv.lean.lean.toString
        args := #["--run", probe.toString, "HttpApp"] }
    child.wait
