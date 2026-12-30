<img src="assets/icon.png" width="128" alt="Crank active: red pixel heart with a yellow syringe">

# Crank

A minimal macOS menu bar utility that keeps your Mac awake. Written in [Blood](https://blood-lang.org/) for Apple Silicon (macOS 15+).

- **Left-click** the heart to toggle keep-awake. A syringe appears in the heart while Crank is active.
- **Right-click** for duration presets (`Indefinitely`, `15m`, `30m`, `1h`, `2h`, `5h`) and display vs. system-only sleep
- Native IOKit power assertions — 0% CPU when idle or awake indefinitely
- Cleanly releases assertions on quit, `Ctrl+C`, `SIGTERM`, or logout

## Install

### DMG

1. Download the latest `Crank-*-arm64.dmg` from [GitHub Releases](https://github.com/luckenco/crank/releases/latest).
2. Open the DMG and drag `Crank.app` to `Applications`.
3. Open **Crank** — the heart appears in your menu bar.

### Nix

Try it directly without installing:

```sh
nix run github:luckenco/crank
```

Pass CLI flags after `--` (e.g. `nix run github:luckenco/crank -- --minutes 60` or `--help`).

Or install it via `nix-darwin` / Home Manager (see [nix-config](https://github.com/luckenco/nix-config) for a full macOS flake setup):

```nix
# flake.nix
inputs.crank = {
  url = "github:luckenco/crank";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

Import the module and enable the service:

```nix
# nix-darwin (or use inputs.crank.homeManagerModules.default for Home Manager)
imports = [ inputs.crank.darwinModules.default ];

services.crank.enable = true;
```

This installs `Crank.app` (and `crank` on `PATH`) and starts it at login via `launchd` (set `services.crank.launchd.enable = false;` to opt out of auto-start).

## Build from source

Requires macOS 15+ (Apple Silicon), Xcode Command Line Tools, and the [Blood toolchain](https://blood-lang.org/) (`0.0.28`).

```sh
blood check
blood test
blood lint

# Run locally (or pass --active / --minutes 60 / --system-only)
blood run

# Build dist/Crank.app and dist/Crank-<version>-arm64.dmg
./scripts/bundle.sh --version 0.1.0 --dmg
```
