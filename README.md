# Car Tycoon

A Roblox car-building tycoon, built with [Rojo](https://rojo.space/).

## Project layout

```
src/
  server/   -- ServerScriptService: server-only logic (DataService, etc.)
  client/   -- StarterPlayerScripts: client-only logic (UI, input, rendering)
  shared/   -- ReplicatedStorage: code shared by both sides (Config, etc.)
default.project.json
```

See [CLAUDE.md](CLAUDE.md) for the architecture rules this project follows
(server-authoritative, single DataService, remotes in `ReplicatedStorage/Remotes`,
balance numbers in `Config`).

## Prerequisites

- [Roblox Studio](https://create.roblox.com/)
- [Aftman](https://github.com/LPGhatguy/aftman) (recommended, manages tool versions)

## Setup

Install the pinned version of Rojo with Aftman:

```bash
aftman install
```

Or install Rojo directly if you don't use Aftman:

```bash
cargo install rojo
```

## Running Rojo

1. Start the Rojo server from the project root:

   ```bash
   rojo serve
   ```

2. In Roblox Studio, install the [Rojo plugin](https://create.roblox.com/store/asset/13916111004) (one-time setup).

3. In Studio, open the Rojo plugin panel and click **Connect**. This syncs
   `src/` into your open place file live — edits to the filesystem appear in
   Studio immediately, and you can test by pressing Play.

4. Stop syncing with the plugin's **Disconnect** button when you're done, and
   stop the server with `Ctrl+C` in the terminal.

## Building a place file

To produce a standalone `.rbxlx` file instead of live-syncing (e.g. for CI or
a one-off build):

```bash
rojo build -o CarTycoon.rbxlx
```
