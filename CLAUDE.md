# Traffic Warden Tycoon

Roblox tycoon game, built by two friends (both working with Claude Code in this repo).
You play a parking/traffic warden: ticket illegally parked cars -> earn money -> upgrade
your gear -> unlock a bigger warden empire. Full design: `docs/GAME_DESIGN.md`.
Plan and task board: `docs/ROADMAP.md`. Team workflow: `docs/TEAMWORK.md`.

**Talk to the humans in Finnish** (they are Finnish). Code, identifiers, comments, commit
messages and in-game text are in **English**.

## How the project is built (important)

- The source of truth is **files in this repo**, synced into Roblox Studio with **Rojo**
  (`default.project.json`). Luau only: `.luau` files.
- **Never edit scripts inside Studio** once Rojo is connected: Rojo overwrites them and the change
  never reaches git. If a script was changed in Studio anyway, export it first (see below).
- **Before the first Rojo connect, and whenever Studio may be ahead of the files:** save a copy of
  the place to `backups/` and run `node tools/export-place.mjs backups/<file>.rbxl --check`.
  Without `--check` it writes Studio's version over the files (commit first).
- **The city (`Workspace.Map`), HQ, models and `ServerStorage` live only in Studio** (Team Create).
  Rojo must never manage them: an empty folder in the project would delete them. Never add
  `Workspace`, `map` or `assets` to `default.project.json`, and keep every
  `$ignoreUnknownInstances: true`.
- `Shared.MapData` is generated in Studio by `ServerStorage.Tools.MapBaker`, so it is not in `src/`.
- Because unknown instances are ignored, deleting or renaming a file does not delete the old script
  in Studio. Delete it there by hand.

```
src/first/    -> ReplicatedFirst                   LoadingScreen.client.luau (runs before anything else)
src/shared/   -> ReplicatedStorage.Shared          GameSettings (easy knobs), Config, Types, Remotes, Format, Upgrades
src/server/   -> ServerScriptService.Server        Main.server.luau + Services/*
src/client/   -> StarterPlayerScripts.Client       Main.client.luau + Controllers/*
reference/    -> (not synced)                      copies of Studio-only scripts (CityGen, MapBaker, MapData)
backups/      -> (not synced, not in git)          .rbxl copies of the place
tools/        -> (not synced)                      export-place.mjs
docs/                                              design, roadmap, teamwork
```

## Architecture rules

- **Server is authoritative.** Money, tickets, upgrades, data: server only. The client sends
  *requests* through RemoteEvents and the server validates everything (types, ranges,
  distance, cost, cooldowns). Never trust client arguments.
- **Assume cheaters from the first line of every feature.** A client can fire any remote with
  any value (NaN, inf, wrong types, huge strings), trigger any ProximityPrompt / Touched from
  anywhere, move its own character (and the car it drives) anywhere, and fire
  `PromptGamePassPurchaseFinished` itself. So:
  - check arguments with `src/server/Guard.luau` (`Guard.finite`, `Guard.int`, `Guard.string`);
    a number that reaches money must be finite (EconomyService also refuses NaN/inf);
  - "is the player close enough" goes through `MovementGuard.near(player, pos, dist)` or
    checks `MovementGuard.trusted(player)` (Services/MovementGuard puts back characters that
    move faster than they can and distrusts them for a few seconds);
  - every server teleport of a character calls `MovementGuard.allow(player)` first;
  - game passes are granted only after `Guard.ownsPass` (UserOwnsGamePassAsync);
  - rate-limit remotes that do work, and keep anything that pays once (rewards, codes,
    cooldowns) in saved data, not only in server memory.
- **One service per system** in `src/server/Services/` (module with `init()`/`start()`),
  started from `Main.server.luau`. Client equivalent: `Controllers/`. Keep `Main` files thin.
- **Only `EconomyService` changes money/tickets**; only `DataService` touches DataStores.
- **All tunable numbers live in `src/shared/Config.luau`** (rewards, costs, timings). Do not
  hard-code balance numbers in services. The most common knobs (money/XP multipliers, car counts,
  staff income, offline pay, popup timings, ...) are in `src/shared/GameSettings.luau`, a short
  commented file Config reads (`S.<Name>`): change those there, not in Config.
- **All RemoteEvents are declared in `src/shared/Remotes.luau`.** Don't create remotes ad hoc.
- **Every text the player sees is a key in `src/shared/locales/*_locale.luau`** (8 languages, same
  keys, English is the default). Use `Locale.get` / `Locale.token` (`src/shared/Locale.luau`); the
  server sends and saves tokens, never ready texts. New text = add the key to all 8 files.
- Data schema lives in `src/shared/Types.luau` + `DataService.defaultData()`. Adding a field =
  add it to the default; `reconcile` fills it in for old saves. Never break old saves.
- Use `CollectionService` tags + Attributes to connect map content to code (example: parts
  tagged `ViolationSpot` define where illegal cars appear) so map makers never edit scripts.
- Prefer small modules over one big script. No `wait()`/`spawn()` -> use `task.wait()`/`task.spawn()`.
- Clean up connections/instances; avoid per-frame work on the server.

## Luau conventions

- 4 spaces, `stylua.toml` is the formatter config. PascalCase for modules/services/types,
  camelCase for functions and locals, UPPER_SNAKE for constants.
- `--!strict` for modules with no instance-path requires; `--!nonstrict` where scripts
  `require(ReplicatedStorage.Shared.X)` (the analyzer can't type paths without a sourcemap).
- Comment the *why*, not the *what*. Every module starts with a short header comment.

## Roblox knowledge

Roblox APIs change fast. When Roblox Studio is open and the Roblox Studio MCP tools are
available, **call `list_roblox_studios`, then `list_roblox_skills` and load the matching skill
before writing Roblox-specific code** (e.g. `rbx-docs-search` for current docs). With Studio open
you can also read the console (`get_console_output`), inspect the tree (`search_game_tree`,
`inspect_instance`), start/stop play (`start_stop_play`) and screenshot (`screen_capture`) to
verify changes - use these for *checking*, not for editing scripts.

## Verifying changes

- `rojo build -o build/test.rbxl` must succeed (catches broken project structure / bad `$path`s).
- Playtest: Rojo connected, Play in Studio, check the Output window for errors and warnings.
- Quick manual loop: walk to a parked car, hold E (the prompt), money goes up, toast appears.

## Working together (two people, one repo)

- `git pull` before starting; work on a branch (`feature/<short-name>`); small commits;
  open a PR / merge into `main` often. Never force-push `main`.
- Check `docs/ROADMAP.md` for who owns what. Don't start editing a file the other person is
  working on - ask first. Different services/controllers = no conflicts.
- When you finish something, tick it off in `docs/ROADMAP.md` and update `docs/GAME_DESIGN.md` if
  the design changed.
- Don't commit secrets, API keys, or `.rbxl` files.
