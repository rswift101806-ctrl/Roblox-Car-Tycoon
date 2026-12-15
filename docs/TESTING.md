# Testing DataService persistence in Studio

A manual smoke test that cash survives leaving and rejoining (i.e. a real
DataStore round trip, not just the in-memory table).

## Prerequisites

1. Open the place in Studio, connected via Rojo (`rojo serve`, plugin
   connected) so `src/` is synced in.
2. **Home tab > Game Settings > Security > "Enable Studio Access to API
   Services"** must be ON. With it off, every DataStore call fails, retries
   exhaust, and `DataService` kicks the player on join instead of silently
   using defaults - that's intentional (see comments in `DataService.luau`),
   but it means the test below won't pass until this is enabled.
3. Use **Play** (F5), not Play Solo in a popped-out window, so there's one
   clearly-addressable local player and the Output window stays visible.

## Run 1 - write a distinctive value and force-save it

Paste into Studio's **Command Bar** (View tab > Command Bar) while in Play
mode, then run it:

```lua
local Players = game:GetService("Players")
local DataService = require(game.ServerScriptService.Server.Services.DataService)
local player = Players:GetPlayers()[1]

repeat task.wait() until DataService.Get(player)

local before = DataService.GetCash(player)
DataService.AddCash(player, 500)
local saved = DataService.Save(player)

print(string.format("[Test] cash %d -> %d, Save() returned %s", before, DataService.GetCash(player), tostring(saved)))
```

Expect output like `[Test] cash 100 -> 600, Save() returned true`. If
`Save()` prints `false`, check the Output window for `[DataService] save
data for ... failed` warnings (API access is probably still off) before
continuing.

## Run 2 - stop, replay, and verify it persisted

1. Click **Stop**.
2. Click **Play** again (same place, same local test account - Studio
   reuses the same placeholder UserId for Play Solo/local testing, so this
   hits the same DataStore key).
3. Paste and run:

```lua
local Players = game:GetService("Players")
local DataService = require(game.ServerScriptService.Server.Services.DataService)
local player = Players:GetPlayers()[1]

repeat task.wait() until DataService.Get(player)

local cash = DataService.GetCash(player)
if cash > 100 then
	print(string.format("TEST PASSED: cash loaded as %d (persisted from last session)", cash))
else
	warn(string.format("TEST FAILED: cash loaded as %d, expected > 100", cash))
end
```

`cash > 100` is the pass condition because 100 is only ever the *default*
for a brand-new save (set in `defaultData()`); a fresh player can never
have more than that on their very first join, so seeing more proves the
DataStore write from Run 1 round-tripped back on this new Play session.

## What this does and doesn't cover

- Covers: `UpdateAsync` write, retry path (if you temporarily disable API
  access you can watch the warnings and the eventual kick), and the save
  triggered on `PlayerRemoving` (stop Play *without* calling `Save()`
  manually in Run 1 - it should still persist, since leaving fires a save).
- Doesn't cover: true session-lock contention between two different
  servers, since every local Studio session shares the same `game.JobId`
  (see the note at the top of `DataService.luau`). Verifying that needs two
  separate published servers (e.g. two Team Create sessions or a published
  place opened twice), which is out of scope for a local smoke test.
