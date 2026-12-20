import Lake
open Lake DSL

package bookshelf where

require pdd_toolkit from git
    "https://github.com/White-Green/prover-driven-toolkit.git" @ "b8179fcaf74ea1445a6cf9fb9417fcb31e03f203"

input_file openapi where
    path := "api/openapi.yaml"

lean_lib Bookshelf where
    globs := #[.one `Bookshelf, .submodules `State,
        .submodules `Config, .submodules `Spec, .submodules `LLMGenerated,
        .one `Entrypoint.Migrate, .one `Entrypoint.Serve]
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
    let template := http.dir / "templates" / "http" / "tests" / "Http.lean"
    IO.FS.withTempDir fun dir => do
        -- The pinned toolkit's probe hardcodes the health endpoint.
        let probe := dir / "Http.lean"
        IO.FS.writeFile probe ((← IO.FS.readFile template).replace "GET /health " "GET /api/health ")
        let child ← IO.Process.spawn {
            cmd := ws.lakeEnv.lean.lean.toString
            args := #["--run", probe.toString, "HttpApp"]
            env := #[("PDD_BOOKSHELF_DB", some (dir / "probe.sqlite3").toString)] }
        child.wait
