# caps-native (`mbt-caps-native`)

Platform drivers for `opraying/caps` (`opraying/caps-native`, `supported_targets = "native+js"`): Apple (shared), macOS, iOS, tvOS, watchOS, visionOS, Android, Linux, Windows and the browser. Each package builds a `CapBundle` from platform APIs; app glue decides which one to mount. No UI framework, no JS engine.

## Layout

| Path | Role |
| --- | --- |
| `CapsApple/` | Shared Apple platform layer used by the Apple packages |
| `CapsMacos/`, `CapsIos/`, `CapsTvos/`, `CapsWatchos/`, `CapsVisionos/` | Apple platform drivers built on `CapsApple` |
| `CapsAndroid/`, `CapsLinux/`, `CapsWindows/` | Android / Linux / Windows platform drivers |
| `CapsWeb/` | Browser driver (`js`) |
| `scripts/` | `ci.sh`, `check-fmt.sh`, `setup-env.sh`, `pack-sdk.sh` |
| `README.md`, `CHANGELOG.md` | Human introduction and release notes |

## Invariants

- **One package per platform**: only `CapsApple` is shared (by the Apple packages).
- **Dependency boundary**: depend on `opraying/caps` and platform bindings only. No UI framework, no JS engine. Views belong to ui-host plugins.
- **No product names**: no app or product names in identifiers, keys, env vars, driver keys or fixtures (including the tvOS/watchOS/visionOS drivers).
- **Target isolation**: `CapsWeb` is the `js` driver; the other packages are `native`. `ci.sh` runs the platform packages that match the host OS.
- **Single-process checking & loop bans**: run one `moon check --deny-warn` invocation per target; never loop `for p in ...; moon check "$p"`, never `rm -rf _build` as a first move, and never run `ci.sh` per save.
- **No machine-local paths or credentials**: resolve tools and SDKs via `PATH` and env vars (`MOON_HOME`, platform SDK variables).
- **Publish target**: published to the local registry only via `mbt-workspace milestone` (never publish manually per repo or to `mooncakes.io`).

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Format & check after a small edit | `./scripts/check-fmt.sh` then `moon check --deny-warn --target native && moon check --deny-warn --target js` | skipping either target |
| R2 | Refresh `.mbti` interface | `moon info --target native` then `moon check --deny-warn --target native` | hand-editing `pkg.generated.mbti` |
| R3 | Whole-module 0-warning check (`native` + `js`) | `moon check --deny-warn --target native && moon check --deny-warn --target js` | per-package loops |
| R4 | Unit tests | `./scripts/ci.sh` (host-platform packages + `CapsWeb`) | testing only one platform package by hand |
| R5 | Formatting check | `./scripts/check-fmt.sh` | skipping the format check |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R7 | Consumer SDK tarball | `./scripts/pack-sdk.sh --check` | packing without `--check` |
| R14 | Clean rebuild if needed | `moon clean && ./scripts/ci.sh` | deleting `_build/` mid-loop |

## Guardrails

- **Write-if-changed**: hand-written source tree (no codegen emitter); keep `moon info` and `moonfmt` idempotent so warm `moon check` stays incremental.
- **Regression check**: after modifying build or packaging scripts, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Ephemeral workspaces (exception, must expire)**: A non-core workspace is allowed ONLY for an isolated branch override, a custom member subset absent from core, or parallel-session isolation. It MUST be named with task + date (`$HOME/.cache/mbt/workspaces/<task>-<MMDD>` or `scratchpad/<task>-ws-<MMDD>`) and MUST be deleted at task end. Backstop collector: `mbt-workspace ws gc --clean` (default expiry 48h; `core` and `proofs/` are never collected). Unnamed or undated workspaces are garbage by definition.
- **Task-end cleanup contract (proof-only retention)**: A task is NOT done until cleanup runs. Delete every build workspace/directory you created (cache workspaces, trial `*-ws` dirs, in-repo `_build/`, introduced `node_modules/`/`target/`), then run `mbt-workspace ws hygiene --clean`. Retain ONLY acceptance/handoff proof under `scratchpad/proofs/<MMDD>-<task>/`: screenshots of finished pages, trimmed logs for failures/blockers, and a short report — enough for a human to verify the result and continue the work. Limits per proof dir: at most 20 files and 100 MB total (one representative screenshot per page; tail logs and redact secrets). Everything else left in `scratchpad/` becomes garbage. The final reply MUST carry a cleanup line — `Cleanup: deleted <dirs>; proofs retained at <path> (<n> files, <size>)` — no cleanup line means the task is incomplete.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
