# Progress

Living log for the autonomous build. Newest entries at the top of each
section.

## Done

- **Driving** (`VehicleBuilder`, `DrivingService`, `DrivingClient`): `SpawnCar`
  builds a drivable car - VehicleSeat chassis + 4 wheels on motorized
  `HingeConstraint`s, no `BodyMover`s - from the player's actual
  `builtCar.stats`, at the plot's new `DriveSpawnPad`; sets network
  ownership to the driver and sits them in the seat; despawns the old
  car on leave, respawn, or a new spawn (one active car per player,
  `Config.Vehicle.SpawnCooldownSeconds` cooldown). `FlipReset` rights a
  car tipped past `Config.Vehicle.FlipResetUpAngleDegrees`, rate-limited.
  A server loop polls every active car's speed every
  `Config.Vehicle.SpeedCheckIntervalSeconds` and clamps it to that car's
  real `MaxSpeed` (plus tolerance) - never trusting the client. Client
  side: engine pitch scaling with speed, a simple speedometer, R-key
  flip-reset request - cosmetic only, default vehicle-follow camera.
  Branch `feature/driving` pushed, PR opened (base `feature/car-builder`,
  not merged): https://github.com/rswift101806-ctrl/Roblox-Car-Tycoon/pull/4
  - **Bugs found & fixed while playtesting**: a wheel hinge's
    `MotorMaxTorque` was a flat `500000`, wildly larger than the seat's
    own `Torque` - it snapped velocity to the seat's target within a
    single physics step, defeating the server's speed-cap clamp entirely
    (confirmed: an injected 80 stud/s overspeed dropped to ~0 within
    50ms, never getting clamped to the intended ~58 cap) and would have
    made acceleration feel like a teleport instead of a ramp. Fixed by
    tying it to the car's own configured `Torque` instead. Fixing that
    exposed a second, more fundamental gap: since the driver owns the
    network for responsive controls, a plain server-side velocity clamp
    could be immediately overwritten by a cheating client's own next
    physics replication - fixed by having a detected violation briefly
    reclaim network ownership to the server during the correction,
    confirmed via a live test (owner goes driver -> server -> driver).
    Also, assigning a `Sound.SoundId` to the placeholder
    `"rbxassetid://0"` triggered a failed-asset console warning even
    when never played; now left unset until a real asset id exists.
  - Playtested end-to-end through the real `SpawnCar`/`FlipReset`
    remotes via the `Roblox_Studio` MCP mirror: spawned car has the
    correct stats-derived `MaxSpeed`/`Torque`/`TurnSpeed`, correct
    network ownership, correctly seated; only one car exists after
    spawning twice and after a forced respawn; `FlipReset` rights a
    flipped car and rejects `NotFlipped` when upright; the speed-cap
    loop clamps an injected overspeed and reclaims/restores network
    ownership around the correction; no console errors.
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

1. **Drag strip** (`feature/drag-strip`, stacked on `feature/driving`) -
   next up.
2. **UI** (`feature/ui`, stacked on `feature/drag-strip`).
3. **Feel pass**: tweens on buttons/cash counter, money popups, purchase/
   sell sound+particle hooks - wherever not already covered while
   building tycoon-core/CarBuilder (bay-stand reveal tween and collect-
   pad label are already done; purchase/sell/build have no sound,
   particle, or money-popup feedback yet). May fold into the new batch's
   own end-of-batch self-review rather than being done as a separate
   pass - deciding once Drag Strip/UI are further along.
4. **Self-review pass** over everything new, for bugs/exploits/leaks,
   once the full Driving/Drag-strip/UI batch is done (the new batch's
   own instructions ask for this explicitly, so it supersedes/absorbs
   the original queue's separate self-review item above). List fixes
   here, not just "reviewed, looks fine" - plus a "how to test
   everything" checklist for the user.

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
- **No per-wheel spring suspension for Driving.** `VehicleSeat` only
  auto-forwards Throttle/Steer to hinge motors reachable through a
  *rigid* connection to the seat (confirmed via the official VehicleSeat
  reference docs) - a spring between a wheel and the chassis breaks that
  detection entirely. Built all 4 wheels on rigid motorized
  `HingeConstraint`s directly off the seat instead: still real
  constraint-based physics, no deprecated `BodyMover`s, and gets
  keyboard/gamepad/mobile input for free via the seat's native
  Throttle/Steer. Real independent suspension travel would need a
  different (more complex, riskier) rig and was judged not worth it for
  this pass.
- **Declined Roblox's newer Server Authority and Input Action System
  features for Driving** (surfaced via `get_best_practices`), because
  both require a game-settings change (`Workspace.AuthorityMode`,
  `Workspace.PlayerScriptsUseInputActionSystem`) that the standing "never
  change game settings" rule rules out. Used classic network ownership +
  a server-side polling speed cap, and classic `UserInputService` input,
  instead - consistent with an earlier session's same call on
  Character Controller Library.
- **Speed-cap enforcement briefly reclaims network ownership on a
  violation** rather than just setting velocity, because the driver
  normally owns the network for responsive controls - a plain clamp
  could otherwise be overwritten by a cheating client's own very next
  physics replication. Confirmed this was a real gap, not a
  hypothetical: see the Driving bug-fix notes above.

## Rojo connection status

Confirmed via a live marker-string test (added a comment to
`Config.luau`, read the Studio ModuleScript's `.Source` directly) that
this session's Rojo process (`rojo serve`, running on the machine per
`tasklist`/`netstat`) is **not** connected to the Studio instance this
session's MCP reaches. Per the standing instruction, continued syncing
every file manually into Studio via the `Roblox_Studio` MCP's
`multi_edit` for all testing in this session (CarBuilder and Driving)
- the repo files remain the source of truth throughout. The user may
need to click "Connect" in the Rojo Studio plugin on this specific
Studio window, or this MCP may be reaching a different Studio window
than the one `rojo serve` is attached to.

## Needs the user's judgment

- (none yet)

## Stuck / skipped

- (none yet)
