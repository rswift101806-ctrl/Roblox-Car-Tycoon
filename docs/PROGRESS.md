# Progress

Living log for the autonomous build. Newest entries at the top of each
section.

## Done

- **CarBuilder** (`GarageService`, `CarBuildService`, `CarModelBuilder`):
  `SelectPart` buys/equips a tier into one of the 5 slots (validated
  slot/tier, blocked once a car is built, rejects re-buying the already-
  equipped tier). `BuildCar` requires all 5 slots equipped, computes
  `CarStats` by summing each slot's tier contribution from
  `Config.Parts`, writes `garage.builtCar` via `DataService`, and spawns
  a placeholder car (tinted chassis + 4 wheels) on the plot's lift.
  `SellCar` requires the player within `Config.Plots.DealershipRadius`
  of their own dealership pad (server-checked position), pays
  `Config.SellPriceMultiplier * stats.value`, records a history entry
  via `DataService.AddCar`, clears `builtCar`/`parts`, and destroys the
  car model. Branch `feature/car-builder` pushed, PR opened (base
  `feature/tycoon-core`, not merged):
  https://github.com/rswift101806-ctrl/Roblox-Car-Tycoon/pull/3
  - **Bug found & fixed while playtesting**: `DataService.TrySpend`
    rejected any `amount <= 0`, which made every tier-1 part
    (intentionally free per Config/DESIGN) fail with
    `InsufficientFunds`. Now only rejects negative amounts.
  - Playtested end-to-end through the real `SelectPart`/`BuildCar`/
    `SellCar` remotes via the `Roblox_Studio` MCP mirror: equipped all
    5 slots at tier 1, confirmed computed stats match hand-calculated
    sums from Config, confirmed slots lock after build and reject a
    duplicate-tier buy, confirmed `SellCar` rejects when far from the
    dealership pad and pays out correctly once in range, confirmed the
    car model is destroyed on sale, no console errors.
- **Tycoon core** (`PlotBuilder`, `PlotService`, `BayEconomyService`): hub +
  8 fixed plots built once at server start; each player auto-assigned a
  plot on join (released on leave), with `Player.RespawnLocation` set to
  their own plot's spawn. Starter bay free, 5 more unlockable at rising
  cost (`Config.Bays.Cost`); passive income ticks into a per-player
  collector every `Config.Bays.TickSeconds`, collected via a `CollectPad`
  click or the `CollectIncome` remote. `PurchaseBay`/`CollectIncome`
  remotes and the matching in-world `ClickDetector`s both go through the
  same rate-limited, `DataService`-backed logic in `BayEconomyService`.
  Bay-stand visuals (owned/buyable/hidden, tweened reveal) driven by
  `PlotBuilder.UpdateBayVisuals`. Added `DataService.PlayerDataLoaded` so
  `BayEconomyService` can push a newly-joined player's initial visuals/
  sync without polling. New `RateLimiter` and `PlayerDataSync` utility
  modules. Branch `feature/tycoon-core` pushed, PR opened (base
  `foundation/design-dataservice-tooling`, not merged):
  https://github.com/rswift101806-ctrl/Roblox-Car-Tycoon/pull/2
  - **Bug found & fixed while playtesting**: `Player.RespawnLocation`
    rejects a plain `Part` - it needs an actual `SpawnLocation` instance.
    `PlotBuilder`'s per-plot spawn point now creates a real
    `SpawnLocation`.
  - Playtested end-to-end through the real `PurchaseBay`/`CollectIncome`
    remotes via the `Roblox_Studio` MCP (Rojo not live-connected, so the
    repo files were mirrored into Studio manually - see "Rojo status"
    below): join → data loads → plot assigned → visuals correct;
    insufficient-funds rejection; immediate-repeat rate-limiting
    rejection; successful purchase after income accrues, with bay
    visuals flipping to Owned and the next bay becoming buyable; no new
    console errors/warnings.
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

1. **Feel pass**: tweens on buttons/cash counter, money popups, purchase/
   sell sound+particle hooks - wherever not already covered while
   building tycoon-core/CarBuilder (bay-stand reveal tween and collect-
   pad label are already done; purchase/sell/build have no sound,
   particle, or money-popup feedback yet).
2. **Self-review pass** over everything new, for bugs/exploits, once the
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
