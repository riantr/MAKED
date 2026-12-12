# Deployment Evidence

## Runtime topology

| Claim | Source | Confidence |
|-------|--------|------------|
| Single native process serves everything | `cmd/server/main.mbt:42-95` | high |
| Listens on port from MAKED_PORT env (default 8080) | `cmd/server/main.mbt:42` | high |
| Listens on host from MAKED_HOST env (default 127.0.0.1) | `cmd/server/main.mbt:43` | high |
| SQLite path from MAKED_DB env (default maked.db) | `cmd/server/main.mbt:44` | high |
| Static files from MAKED_DIST env (default frontend/dist) | `cmd/server/main.mbt:45` | high |
| Warns if dist directory not found at startup | `cmd/server/main.mbt:46-47` | high |
| Middleware order: static_files → spa_fallback → routes | `cmd/server/main.mbt:79-84` | high |
| No TLS, no reverse proxy; MAKED_HOST widens the reach | `cmd/server/main.mbt:63-67` | high |
| The image health-checks `GET /api/status`, and the server serves that route | `Dockerfile:113-114`, `backend/api.mbt:19` | high |

## Build pipeline

| Claim | Source | Confidence |
|-------|--------|------------|
| Backend built with `--target native` | `cmd/server/moon.pkg:11` | high |
| Frontend built with `--target js` | `cmd/web/moon.pkg:7` | high |
| cmd/web produces single self-contained main.js | `cmd/web/main.mbt:1-6` | high |
| No bundler or import map needed | `cmd/web/main.mbt:4-5` | high |
| frontend/dist contains index.html, main.js, styles.css | `frontend/dist/` directory listing | high |
| Native build output is `_build/native/release/build/cmd/server/server` | `tools/contract-test.sh:100` | high |
| Js build output is `_build/js/release/build/cmd/web/web.js` | `build.ps1:26` | high |
| `build.ps1`, `ci.yml` and the `Dockerfile` stage the bundle into `frontend/dist/main.js` | `build.ps1:28`, `.github/workflows/ci.yml:247`, `Dockerfile:75` | high |

## Network boundaries

| Claim | Source | Confidence |
|-------|--------|------------|
| The one outbound call is the corpus fetch | `backend/corpus_sources.mbt:974` (`@http.get(url)`) | high |
| SQLite accessed via FFI, not network | `backend/database.mbt:27` (`sqlite3.Connection::open`) | high |
| Static files read via core/async/fs | `backend/maked_app.mbt:112` (`@fs.read_binary`) | high |

## Deployment gaps (evidence of absence)

| Gap | Evidence | Confidence |
|-----|----------|------------|
| No systemd unit | `find` for *.service returns nothing | high |
| No structured logging | The request log is one `eprintln` line per request (`backend/maked_app.mbt:78`) | high |
| No exported metrics | No prometheus, open telemetry, or stats imports, and no `/metrics` endpoint | high |
| No backup strategy | No cron, no WAL config, no backup code | high |
| The run's metrics are computed, not exported | `backend/metrics.mbt:121-126` (`measure`), reported in the session payload (`backend/session.mbt:919`) | high |

## What is no longer a gap

| Was a gap | Now | Source |
|-----------|-----|--------|
| No Dockerfile | `Dockerfile` builds the bundle and the native server, and `docker-compose.yml` runs it | `Dockerfile`, `docker-compose.yml` |
| No CI/CD beyond copilot setup | `.github/workflows/ci.yml` runs six jobs on every push, and `publish.yml` builds the release | `.github/workflows/ci.yml`, `.github/workflows/publish.yml` |
| No tests in CI | `moon test` runs for both targets, plus the contract, component, static and dynamic analysis gates | `.github/workflows/ci.yml` |
| No prebuilt binaries | Three platforms are built and attached to the release: linux-x86_64, macos-arm64, windows-x64 | `.github/workflows/publish.yml` |
| No health check endpoint | The image declares a `HEALTHCHECK` that polls `GET /api/status`, and the server serves that route | `Dockerfile:113-114`, `backend/api.mbt:19` |
