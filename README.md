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
- [Rokit](https://github.com/rojo-rbx/rokit) (recommended, manages tool versions)

## Setup

Install the pinned version of Rojo with Rokit:

```bash
rokit install
```

Or install Rojo directly if you don't use Rokit:

```bash
cargo install rojo
```

Install the Rojo Studio plugin (one-time setup; re-run after a Rojo version
bump):

```bash
rojo plugin install
```

If that errors with "Couldn't find registry keys, Roblox might not be
installed" even though Studio is installed, Rojo couldn't resolve the Studio
install path on this machine - download `Rojo.rbxm` from the
[matching GitHub release](https://github.com/rojo-rbx/rojo/releases) instead
and drop it directly into `%LOCALAPPDATA%\Roblox\Plugins\`. Restart Studio
afterwards so it picks up the new plugin file.

## Running Rojo

1. Start the Rojo server from the project root:

   ```bash
   rojo serve
   ```

2. In Studio, open the Rojo plugin panel and click **Connect**. This syncs
   `src/` into your open place file live — edits to the filesystem appear in
   Studio immediately, and you can test by pressing Play.

3. Stop syncing with the plugin's **Disconnect** button when you're done, and
   stop the server with `Ctrl+C` in the terminal.

## Building a place file

To produce a standalone `.rbxlx` file instead of live-syncing (e.g. for CI or
a one-off build):

```bash
rojo build -o CarTycoon.rbxlx
```
