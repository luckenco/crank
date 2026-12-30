# Crank

A lightweight macOS menu bar utility (like Caffeine) written in [Blood](https://blood-lang.org/) with a small Objective-C AppKit + IOKit shim.

## Features

- **Left-click** the menu bar cup icon to toggle keep-awake on/off immediately (remembers your last chosen duration).
- **Right-click** (or Control/Option-click) for presets (`Indefinitely`, `15m`, `30m`, `1h`, `2h`, `5h`), `Keep Display Awake` vs system-only sleep prevention, and `Quit`.
- Uses native **SF Symbols** (`cup.and.saucer` / `cup.and.saucer.fill`) and **IOKit** power assertions (`IOPMAssertionCreateWithName`).
- Sleeps at 0% CPU when inactive or awake indefinitely; wakes once per second only during timed countdowns.
- Cleanly releases the power assertion on quit, `Ctrl+C`, `SIGTERM`, or logout.

## Prerequisites

- macOS 15+ on Apple Silicon
- Xcode Command Line Tools (`clang`)
- [Blood toolchain](https://blood-lang.org/) (`~/.blood/bin/blood`)

## Usage

```sh
# Check, test, and lint
blood check
blood test
blood lint

# Run directly from the terminal
blood run

# Start already awake, or with a countdown
blood run -- --active
blood run -- --minutes 60
blood run -- --active --system-only
blood run -- --help
```

## Build a `.app` bundle

```sh
chmod +x scripts/bundle.sh
./scripts/bundle.sh
open dist/Crank.app
```

## Layout

- `package.blood` — package manifest and macOS FFI link rules (`AppKit`, `Foundation`, `IOKit`)
- `src/state.blood` — pure Blood state machine, countdown formatting, and CLI parser
- `src/state_tests.blood` — unit tests for state transitions, formatting, and CLI flags
- `src/main.blood` — FFI bindings, event loop, and CLI entry point
- `native/crank_mac.m` — minimal Objective-C ARC shim for `NSStatusItem`, `NSMenu`, and `IOKit`
- `scripts/bundle.sh` — builds `dist/Crank.app` (`LSUIElement = true`)
