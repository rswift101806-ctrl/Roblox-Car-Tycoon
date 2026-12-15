# Progress

Living log for the autonomous build. Newest entries at the top of each
section.

## Done

- **Tooling**: Switched from Aftman to Rokit. `rokit.toml` pins
  `rojo-rbx/rojo@7.7.1`, installed via `rokit install`. Verified
  `default.project.json` maps `src/server` -> `ServerScriptService/Server`,
  `src/client` -> `StarterPlayer/StarterPlayerScripts/Client`,
  `src/shared` -> `ReplicatedStorage/Shared`, and
  `ReplicatedStorage/Remotes` exists, via a one-shot `rojo build` (not
  `rojo serve` - the user runs that themselves). Studio plugin installed
  **manually**: `rojo plugin install` fails on this machine with
  "Couldn't find registry keys, Roblox might not be installed" even
  though Studio is installed and working (confirmed via the
  `Roblox_Studio` MCP connection). Worked around by downloading
  `Rojo.rbxm` from the matching GitHub release and dropping it into
  `%LOCALAPPDATA%\Roblox\Plugins\` directly - documented in README.md.
  **Needs the user's Studio restarted** to pick up the manually-dropped
  plugin file.
- **docs/DESIGN.md**: rewritten to reconcile the original garage/build/
  drag-strip plan with the full queue's scope - 8 plots around a hub, 6
  bays per plot (1 free + 5 purchasable) with passive income into a
  collector, 5 part slots (added `Paint`) each with 5 tiers, a
  dealership sell pad, feel/juice hooks, the full remotes table, the
  data schema, and a first-pass progression curve.
- **DataService**: DataStoreService persistence - session locking
  (JobId + timestamp, rejects a second server within 30s of another's
  lock), retries with backoff (5 attempts) on every DataStore call,
  autosave every 60s, save on `PlayerRemoving` and `BindToClose`, and
  versioned schema migrations (`SCHEMA_VERSION = 3`: v1->v2 adds the
  `Paint` slot, v2->v3 adds the bay economy fields). Accessors added for
  garage parts/builtCar, best drag time, and the bay economy
  (`GetEconomy`/`AddPendingIncome`/`CollectIncome`/`SetBaysOwned`).
- **Config**: seeded real numbers for bay costs/income, all 5 parts x 5
  tiers (`Cost`/`Speed`/`Acceleration`/`Handling`/`Value`), sell price
  multiplier, drag strip leaderboard size, and feel placeholders
  (sounds/particles/tween durations).
- **docs/TESTING.md**: manual Studio smoke test for DataService (cash
  survives a Stop/Play rejoin, i.e. a real DataStore round trip).
- Branch `foundation/design-dataservice-tooling` pushed, PR opened:
  https://github.com/rswift101806-ctrl/Roblox-Car-Tycoon/pull/1 (not
  merged - do not merge per the standing rule).

## Left (queue order)

1. **Tycoon core** (`PlotService`, `BayEconomyService`): 8 plots around a
   hub, auto-assign on join / release on leave; starter bay free + 5
   purchasable with rising cost; passive income per bay into a collector;
   collect pad/button; purchase buttons that appear in order as earlier
   ones are bought (tweened per the Feel section in DESIGN.md).
2. **CarBuilder**: 5 slots (engine/tires/body/turbo/paint) x 5 tiers;
   assemble on the lift with placeholder block/mesh parts; sell at the
   dealership pad for cash from the `Value` stat.
3. **Feel pass**: tweens on buttons/cash counter, money popups, purchase/
   sell sound+particle hooks - wherever not already covered while
   building 1-2.
4. **Self-review pass** over everything new, for bugs/exploits, once the
   queue above is done. List fixes here, not just "reviewed, looks fine."

## Decisions made and why

- Split "bay" (passive income building) from "lift" (where cars are
  built) as distinct concepts, since the original queue message reused
  "bay" for both and that would have conflated two different mechanics
  under one word. See DESIGN.md's Terminology section.
- Added an explicit `Value` stat (separate from Speed/Acceleration/
  Handling) driven mostly by `Paint` and partially by every other slot,
  so sell price has its own build-decision axis instead of just being a
  function of race performance.
- `Turbo` intentionally subtracts from `Handling` - a deliberate
  speed-vs-control tradeoff, not an oversight.
- Chose Rokit over Aftman because the user explicitly asked for Rokit in
  a follow-up message; removed `aftman.toml` entirely rather than keeping
  both.

## Needs the user's judgment

- (none yet)

## Stuck / skipped

- (none yet)
