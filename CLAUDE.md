# CLAUDE.md

Guidance for Claude Code (and any other agent) working in this repository.

## Language

- All code is Luau with `--!strict` at the top of every file.

## Architecture rules

- **Server-authoritative.** Never trust the client. The server is the only
  source of truth for game state — cash, cars owned, upgrades, anything that
  affects progression or economy. Clients only request actions and render
  results; they never decide outcomes.
- **One DataService.** All player data reads and writes go through a single
  `DataService` module (`src/server/Services/DataService.luau`). No other
  module touches player data directly or keeps its own copy of it.
- **Remotes live in `ReplicatedStorage/Remotes`.** Every RemoteEvent/
  RemoteFunction is created there and nowhere else. Validate all arguments
  coming from a remote on the server before acting on them.
- **One Config module for balance numbers.** All prices, speeds, payouts,
  and other tunable/balance numbers live in `src/shared/Config.luau`. No
  magic numbers for game balance scattered across other files.

## Folder layout

```
src/
  server/   -- ServerScriptService: server-only logic (DataService, etc.)
  client/   -- StarterPlayerScripts: client-only logic (UI, input, rendering)
  shared/   -- ReplicatedStorage: code and data used by both sides (Config, etc.)
```
