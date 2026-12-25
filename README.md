# Escape From North Korea Roblox

A story-driven chase obby for solo play and parties of up to five, built with [Rojo](https://rojo.space/) and strict Luau (`--!strict`).

See [Escape_From_North_Korea_Game_Plan.md](Escape_From_North_Korea_Game_Plan.md) for the game design and milestone plan.

## Project Structure

`default.project.json` maps the repository into Roblox Studio services:

| Repository path | Roblox instance path | Purpose |
| --- | --- | --- |
| `src/shared/` | `ReplicatedStorage.Shared` | Pure-Luau shared constants, types, state models, and networking contracts |
| `src/server/` | `ServerScriptService.Server` | Server entrypoints, services, bootstrap, and chapter logic |
| `src/graybox/` | `ServerStorage.GrayboxBuilders` | Procedural graybox geometry builders bound via `CollectionService` tags |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` | Client entrypoints, controllers, and UI |
| `tests/` | *(not synced)* | Lune unit test runner (`tests/run.luau`) and `*.spec.luau` suites |

## Local Setup

Install [Rokit](https://github.com/rojo-rbx/rokit), then install the pinned toolchain from `rokit.toml` (`rojo`, `stylua`, `selene`, and `lune`):

```sh
rokit install
```

Make sure `$HOME/.rokit/bin` is on your `PATH`.

## Syncing With Roblox Studio

Start the Rojo live-sync server:

```sh
rojo serve
```

In Roblox Studio, open the **Rojo** plugin and connect to `localhost:34872`. Changes saved under `src/` sync into Studio automatically.

## Building Locally

Build a standalone place file (gitignored):

```sh
rojo build -o build.rbxl
```

## Formatting, Linting, and Tests

Run the full verification suite locally (matches `.github/workflows/ci.yml`):

```sh
stylua --check src tests
selene src tests
rojo build -o build.rbxl
lune run tests/run.luau
```

To auto-format all Luau files:

```sh
stylua src tests
```

### Writing Unit Tests

Add test files named `*.spec.luau` anywhere under `tests/`. Each spec module should start with `--!strict` and return either:

- A table mapping test names (`string`) to test functions (`() -> ()`), or
- A single test function (`() -> ()`).

Run all discovered specs with `lune run tests/run.luau`.

## Conventions

- Start every `.luau` file with `--!strict`.
- Use `task.wait`, `task.spawn`, and `task.delay` (never deprecated `wait`, `spawn`, or `delay`).
- Prefix unused parameters with `_`.
- Keep pure-Luau modules under `src/shared/` free of top-level `game:GetService(...)` calls so they remain testable under Lune.
- Never commit `build.rbxl` or other generated `*.rbxl` / `*.rbxlx` files.
