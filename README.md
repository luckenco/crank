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

## Build a `.app` bundle and `.dmg`

```sh
# Build and ad-hoc sign dist/Crank.app (with Hardened Runtime)
./scripts/bundle.sh --version 0.1.0
open dist/Crank.app

# Also package dist/Crank-0.1.0-arm64.dmg
./scripts/bundle.sh --version 0.1.0 --dmg

# Sign with a Developer ID certificate (adds secure timestamp and signs the DMG)
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  ./scripts/bundle.sh --version 0.1.0 --dmg
```

Pass `--dmg-only` to wrap an already-built (and optionally notarized/stapled) `dist/Crank.app` into a DMG without rebuilding or re-signing the app bundle.

## GitHub Releases

Pushing a semver tag (`v*`, e.g. `v0.1.0`) triggers [`.github/workflows/release.yml`](.github/workflows/release.yml), which checks/tests/lints, builds `Crank.app`, signs and notarizes both the `.app` and `Crank-<version>-arm64.dmg` using Apple Developer ID credentials, generates `SHA256SUMS`, and publishes a GitHub Release.

Required repository secrets for tagged releases:

- `DEVELOPER_ID_CERT_P12` — base64-encoded Developer ID Application `.p12` certificate
- `DEVELOPER_ID_CERT_PASSWORD` — password for the `.p12` archive
- `CODESIGN_IDENTITY` — signing identity (e.g. `Developer ID Application: ...`)
- `APP_STORE_CONNECT_KEY_P8` — App Store Connect API `.p8` key (raw PEM or base64)
- `APP_STORE_CONNECT_KEY_ID` — App Store Connect API Key ID
- `APP_STORE_CONNECT_ISSUER_ID` — App Store Connect API Issuer ID

You can also trigger the workflow manually via `workflow_dispatch` to run a dry-run build and upload an ad-hoc-signed DMG artifact without configuring signing secrets.

## Layout

- `package.blood` — package manifest, pinned Blood toolchain (`0.0.19`), and macOS FFI link rules (`AppKit`, `Foundation`, `IOKit`)
- `src/state.blood` — pure Blood state machine, countdown formatting, and CLI parser
- `src/state_tests.blood` — unit tests for state transitions, formatting, and CLI flags
- `src/main.blood` — FFI bindings, event loop, and CLI entry point
- `native/crank_mac.m` — minimal Objective-C ARC shim for `NSStatusItem`, `NSMenu`, and `IOKit`
- `packaging/Info.plist` — `Info.plist` template (`com.luckenbach.crank`, `LSUIElement = true`)
- `scripts/bundle.sh` — builds, signs, and packages `dist/Crank.app` and `dist/Crank-<version>-arm64.dmg`
- `.github/workflows/release.yml` — macOS signing, notarization, and GitHub Releases workflow
