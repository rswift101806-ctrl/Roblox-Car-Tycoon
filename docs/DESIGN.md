# Design: Car-Building Tycoon

Everything here follows [CLAUDE.md](../CLAUDE.md): server-authoritative,
one `DataService`, remotes in `ReplicatedStorage/Remotes`, balance numbers
in `Config`. Config values quoted below are first-pass placeholders (see
"Progression curve") - expect to retune them after real playtesting.

## Core loop

```
Join -> assigned one of 8 plots around the central hub
     -> plot has 6 bays: 1 free starter bay + 5 unlockable (rising cost)
     -> owned bays generate passive income into a collector over time
     -> collect it at the collect pad -> cash
     -> spend cash on parts (5 slots, 5 tiers each) at the lift
     -> Build -> car stats computed server-side, car spawns on the lift
     -> either:
          - sell it at the dealership pad for cash (price from Value stat), or
          - drive it to the shared drag strip for a timed run + leaderboard
     -> repeat: better parts -> faster/pricier car -> more bays -> repeat
```

Two income streams feed the same `cash` number: passive bay income
(idle-tycoon style) and active car building/selling/racing. A player has
at most one built car at a time; selling (or rebuilding) frees the slots.

## Terminology

- **Plot** - one player's claimed area around the hub. Contains the bays,
  the lift, the collect pad, and the dealership pad.
- **Bay** - a passive-income tycoon building. 6 per plot (1 free, 5
  purchasable). Bays do not build cars - they only generate income.
- **Lift** - the single, always-free station in a plot where the player
  equips parts and builds their car. Not one of the 6 bays.
- **Collect pad** - where accumulated bay income (the "collector") is
  turned into cash.
- **Dealership pad** - where a built car is sold for cash.
- **Drag strip** - the one strip shared by every plot, for timed races and
  the leaderboard.

## Systems

### 1. Plot System (`PlotService`)

Assigns each player one of the 8 fixed plots around the hub and tracks the
mapping both ways (player -> plot, plot -> player).

- Plot assignment is **runtime/session state**, not persisted player data
  - it doesn't touch cash, parts, bays, or cars, so it lives in
  `PlotService`, not `DataService`.
- On `PlayerAdded`: claim a free plot. MVP caps the server at 8 players
  (or lets extras spectate from the hub) - decide once the hub layout
  exists.
- On `PlayerRemoving`: free the plot, destroy any car currently built
  there.

No remotes of its own - other systems ask `PlotService` for "this
player's plot" (where to spawn bays/the built car, where the lift/pads
are).

### 2. Bay Economy System (`BayEconomyService`)

Classic tycoon purchase-button progression for the 6 bays per plot.

- Every `Config.Bays.TickSeconds`, every plot's owned bay count
  (`DataService.GetEconomy(player).baysOwned`) adds
  `baysOwned * Config.Bays.IncomePerBayPerTick` to that player's
  `pendingIncome` via `DataService.AddPendingIncome`. This loop lives in
  `BayEconomyService`, not `DataService` - `DataService` only exposes the
  accessors, it never runs game logic itself.
- Purchase buttons for bays 2-6 start hidden/disabled; each becomes
  visible (tweened in - see "Feel") only once the previous bay is owned,
  classic tycoon style. Buying bay N costs `Config.Bays.Cost[N]`, validated
  and paid for via `DataService.TrySpend`, then
  `DataService.SetBaysOwned(player, N)`.
- The collect pad calls `CollectIncome` and pays out the full
  `pendingIncome` as cash in one shot.

**Remotes:** `PurchaseBay`, `CollectIncome`

### 3. Parts & Garage System (`GarageService`)

Five slots - `Engine`, `Tires`, `Body`, `Turbo`, `Paint` - each with 5
tiers (`Junk`/`Street`/`Sport`/`Race`/`Legendary`, `Config.TierNames`).
Each `(slot, tier)` pair has a fixed
`{Cost, Speed, Acceleration, Handling, Value}` entry in `Config.Parts`.
Equipping a slot is a direct purchase: pay the tier's cost, that tier
becomes the slot's current selection (no refund for the old tier in the
MVP).

- Validate on the server for every request: slot name is one of the five,
  tier is an integer 1-5, player has enough cash
  (`DataService.TrySpend`), and the player doesn't already have a built
  car ready to sell (slots lock once a car is built - see System 4).
- Equipping is stored per-player in `DataService` (it's progression
  state), as `garage.parts[slot] = tier`.
- Stats are *derived*, not stored, until build time: speed/acceleration/
  handling/value are computed by summing the five equipped tiers'
  contributions. `Paint` contributes to `Value` only, never to
  performance. `Turbo` intentionally subtracts from `Handling` as a
  speed/control tradeoff.

**Remote:** `SelectPart`

### 4. Car Build & Sell System

Turns the current part selection into a concrete, drivable car on the
lift, and later turns that car into cash at the dealership pad. No
separate persistent service module - this is orchestration logic in the
server's plot code that reads and writes through `DataService` and
`GarageService`; it owns no player data of its own.

**Build:**
- Requires all 5 slots equipped (tier >= 1) and no car already built.
- Server computes `stats` from the 5 equipped tiers via `Config.Parts`.
- Server writes `garage.builtCar = { stats, partsSnapshot, builtAt }` via
  `DataService`, then spawns the physical car on the lift. MVP visuals are
  placeholder colored blocks/meshes sized or tinted by tier - real art
  comes later.
- The car's drivetrain (however it's implemented - VehicleSeat or
  otherwise) is configured from `stats.speed`/`stats.acceleration`/
  `stats.handling` so performance differences are real physics, not a
  display-only number. The drag strip timer only ever measures the actual
  elapsed time of that physical car crossing two checkpoints - never a
  client-reported or computed-from-stats value (see System 5).
- Slots are now locked: `SelectPart` requests are rejected while
  `builtCar` is set, so parts can't change underneath a car that already
  exists (sell or rebuild first).

**Sell:**
- Requires a `builtCar` to exist and the player to be at the dealership
  pad on their own plot (server checks position/`CFrame`, never trusts a
  client "I'm there" flag).
- Sell price is computed server-side as
  `Config.SellPriceMultiplier * sum(stats.value across the 5 slots)` -
  never sent by the client.
- Server pays out via `DataService.AddCash`, clears `garage.builtCar` and
  `garage.parts` (fresh start), destroys the physical car.

**Remotes:** `BuildCar`, `SellCar`

### 5. Drag Strip System (`DragStripService`)

One shared strip for all players. A run is timed by two fixed checkpoint
parts (start line, finish line) using their `Touched` events on the
server - the client never reports its own time or position for scoring.

- `RequestRace`: player asks to start a run. Server checks the player has
  a built car and isn't already mid-run, then arms them for the next
  start-line touch (or teleports them to a queued start position - decide
  once the strip's physical layout exists).
- Start-line touch (server-authoritative): if the touching part belongs to
  an armed player's car, record `startTime = os.clock()` for that player.
- Finish-line touch: if the touching part belongs to a player with a
  recorded `startTime`, compute `elapsed = os.clock() - startTime`, clear
  their run state, and:
  - fire `RaceFinished` to that player with their time,
  - compare `elapsed` against their personal best; if it's a new best,
    persist it via `DataService.TrySetBestDragTime`,
  - update the in-memory top-N leaderboard and broadcast
    `LeaderboardUpdated` to everyone if the top-N changed.
- The leaderboard (ranked list of `{player name, time}`) is a **runtime
  cache** in `DragStripService`, not itself persisted player data - it's
  always derivable by re-ranking players' `bestDragTime` values, which
  *are* persisted through `DataService`. This keeps "all player data
  through one DataService" intact while letting the race system own its
  own ranking cache.

**Remotes:** `RequestRace`, `RaceFinished` (server->client),
`LeaderboardUpdated` (server->client, broadcast)

## Feel / juice

Not a separate service - these are presentation hooks called from the
systems above, driven entirely by `Config` so there's one place to retune
timings/sounds, never magic numbers inline:

- **Purchase buttons** (bays, parts) tween in (`Config.Tweens.ButtonAppear`)
  rather than popping, and play `Config.Sounds.Purchase` +
  `Config.Particles.Purchase` on the server-confirmed purchase - the
  client never plays the "success" feedback itself off of its own request,
  only off the server's actual confirmation, so a rejected purchase never
  shows a false success.
- **Cash counter** counts up/down over `Config.Tweens.CashCountUp` instead
  of snapping, whenever `PlayerDataUpdated` changes `cash`.
- **Money popups**: a floating `+$123`/`-$123` label (lifetime
  `Config.Tweens.MoneyPopup`) spawns at the point of the action (the pad,
  the button) for every cash change, so the player never has to wonder if
  a click worked.
- **Sell**: `Config.Sounds.Sell` + `Config.Particles.Sell` at the
  dealership pad on a confirmed sale.
- **Bay unlock**: `Config.Sounds.BayUnlocked` plus the next button tweening
  in, so unlocking visibly "opens up" the next purchase.

Every action a player takes should produce an immediate, server-confirmed
visual/audio response - silence on click is treated as a bug.

## Remotes (all under `ReplicatedStorage/Remotes`)

| Remote | Type | Direction | Purpose |
|---|---|---|---|
| `PurchaseBay` | RemoteFunction | client -> server | Buy the next bay. No args (always "the next unowned one"). Returns `{success, reason?, cash, economy}`. |
| `CollectIncome` | RemoteFunction | client -> server | Collect accumulated bay income. No args. Returns `{success, reason?, collected, cash}`. |
| `SelectPart` | RemoteFunction | client -> server | Buy/equip a tier in a slot. Args: `slot: string, tier: number`. Returns `{success, reason?, cash, garage}`. |
| `BuildCar` | RemoteFunction | client -> server | Finalize equipped parts into a drivable car. No args. Returns `{success, reason?, stats}`. |
| `SellCar` | RemoteFunction | client -> server | Sell the currently built car. No args. Returns `{success, reason?, cashEarned, cash}`. |
| `RequestRace` | RemoteFunction | client -> server | Arm the player for a timed run on the drag strip. No args. Returns `{success, reason?}`. |
| `RaceFinished` | RemoteEvent | server -> client (owner) | Reports a completed run's time and whether it was a new personal best. |
| `LeaderboardUpdated` | RemoteEvent | server -> client (broadcast) | Pushes the current top-N drag strip leaderboard whenever it changes. |
| `PlayerDataUpdated` | RemoteEvent | server -> client (owner) | Passive sync of the player's own `cash`/`garage`/`economy` state after any change, so the UI doesn't need to re-request it after every action. |

Every RemoteFunction validates its arguments' types and ranges on the
server before touching any state, independent of whatever the client sent
as "current" values. Remotes that spend or earn cash also rate-limit
(reject requests from the same player faster than the action could
plausibly complete, e.g. no two `BuildCar` calls within the same second)
so a client can't spam a request to race a retry/backoff window or double
-spend across two in-flight requests.

## Data schema

Lives in [`DataService.luau`](../src/server/Services/DataService.luau),
which is also where the version number and migration chain for this shape
are defined:

```luau
type PartSlot = "Engine" | "Tires" | "Body" | "Turbo" | "Paint"

type GarageParts = { [PartSlot]: number } -- tier per slot; 0 = empty

type CarStats = {
	speed: number,
	acceleration: number,
	handling: number,
	value: number,
}

type BuiltCar = {
	stats: CarStats,
	partsSnapshot: GarageParts, -- tiers locked in at build time
	builtAt: number, -- os.time(), for future cosmetics/history
}

type GarageState = {
	parts: GarageParts,
	builtCar: BuiltCar?, -- nil until Build succeeds
}

type PlotEconomy = {
	baysOwned: number, -- 1-6; starts at 1 (the free starter bay)
	pendingIncome: number, -- accumulated, uncollected cash in the collector
}

type PlayerData = {
	cash: number,
	cars: { string }, -- sold-car history/names
	garage: GarageState,
	bestDragTime: number?, -- seconds; nil until their first finished run
	economy: PlotEconomy,
}
```

`DataService` stores this wrapped in a versioned record
(`{schemaVersion, data, sessionLock}`) so the shape above can keep
changing - add a field, bump `SCHEMA_VERSION`, add a
`migrations[oldVersion]` step that upgrades a raw record one version at a
time. See the comment block at the top of `DataService.luau` for the
version history so far.

`Config.luau` holds every balance number these systems need: `Parts`
(cost/stats per slot/tier), `Bays` (unlock costs, income rate),
`SellPriceMultiplier`, `DragStrip.LeaderboardSize`, plus `Sounds`/
`Particles`/`Tweens` for the feel hooks above. No magic numbers for any of
this outside `Config`.

## Progression curve

First-pass numbers (all in `Config`), meant to be retuned after real
playtesting - the shape of the curve matters more than the exact digits:

- **Start:** 100 cash, 1 free bay, all slots at tier 0 (unequipped).
- **Early game (bays):** bay 2 costs 250 - affordable almost immediately
  from starting cash plus one or two income ticks. Costs roughly triple
  per bay after that (250 / 750 / 2,000 / 5,000 / 12,000) so each purchase
  button feels like a real milestone, not a rounding error.
  `IncomePerBayPerTick = 5` every 10s, so a fully-upgraded plot (6 bays)
  earns 30 cash/10s passively - enough to matter, not enough to replace
  actively building/selling cars.
- **Early game (parts):** tier 1 of every slot is free (0 cost) so a
  player can build *a* car - just a slow one - before earning anything,
  guaranteeing the Build/Sell/Race loop is reachable in the first minute.
  Tier 2 parts cost 100-350 depending on slot, reachable from early bay
  income or one cheap sell.
- **Mid game:** tiers 3-4 (600-2,800 per part, five slots) is where the
  loop compounds - selling a tier-3-ish car (summed `Value` in the
  low-to-mid hundreds) funds the next tier upgrade and/or the next bay.
- **Late game:** tier 5 ("Legendary") parts cost 2,500-7,500 each
  (~25,000 for a full set) and the top bay costs 12,000 - these are
  long-term goals, not something reachable in one sitting, and a
  `Legendary` car's summed `Value` (~4,800) sells for enough to be a
  visible milestone rather than a rounding error on the way to the next
  one.
- **Racing vs. selling:** stats and `Value` are both driven by the same
  five tier choices, so there's a real build decision (a `Turbo`-heavy car
  races faster but has worse `Handling`; a `Paint`-heavy build sells for
  more but doesn't race any better) rather than one dominant strategy.

## Out of scope for this MVP

- DataStore persistence beyond what `DataService` already implements
  (session locking/retries/autosave/versioning are in; this just means no
  further persistence work needed here, not that it's missing).
- Cosmetic car models per tier/part beyond simple placeholder shapes/tints.
- More than one car built at a time, trading/listing built cars, or a
  player-to-player market.
- Queueing/lane assignment if multiple players race the drag strip at once
  (MVP: one lane, "busy" players get rejected by `RequestRace` until the
  strip is free).
- Real gamepass/product IDs, publishing the place, or changing game
  settings - all explicitly deferred to the project owner's judgment.
