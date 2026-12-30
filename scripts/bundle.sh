#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Crank"
DISPLAY_NAME="Crank"
DIST_DIR="$ROOT_DIR/dist"
BUNDLE_DIR="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$BUNDLE_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

BLOOD_BIN="${BLOOD_BIN:-$(command -v blood || echo "$HOME/.blood/bin/blood")}"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
CREATE_DMG="${CREATE_DMG:-0}"
DMG_ONLY="${DMG_ONLY:-0}"
CODESIGN_IDENTITY="${CODESIGN_IDENTITY:--}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dmg)
            CREATE_DMG=1
            shift
            ;;
        --dmg-only)
            CREATE_DMG=1
            DMG_ONLY=1
            shift
            ;;
        --version)
            VERSION="${2:?--version requires a value}"
            shift 2
            ;;
        --build-number)
            BUILD_NUMBER="${2:?--build-number requires a value}"
            shift 2
            ;;
        -h|--help)
            cat <<'EOF'
Usage: ./scripts/bundle.sh [--dmg | --dmg-only] [--version X.Y.Z] [--build-number N]

Options:
  --dmg               Also package dist/Crank-<version>-arm64.dmg
  --dmg-only          Package existing dist/Crank.app into DMG (preserves stapled ticket)
  --version X.Y.Z     CFBundleShortVersionString (default: 0.1.0)
  --build-number N    CFBundleVersion (default: 1)

Environment variables:
  BLOOD_BIN           Path to blood CLI (default: blood in PATH or ~/.blood/bin/blood)
  CODESIGN_IDENTITY   Signing identity (default: "-" for ad-hoc signing)
  VERSION             CFBundleShortVersionString (default: 0.1.0)
  BUILD_NUMBER        CFBundleVersion (default: 1)
  CREATE_DMG          Set to 1 to also package a .dmg in dist/
EOF
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]]; then
    echo "Invalid version '$VERSION' (expected semver like 0.1.0 or 0.1.0-rc.1)" >&2
    exit 1
fi

build_icon() (
    local tmp iconset
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/crank-icon.XXXXXX")"
    trap 'rm -rf "$tmp"' EXIT
    iconset="$tmp/AppIcon.iconset"
    mkdir "$iconset"
    xcrun swift scripts/app-icon.swift assets/icon.png "$iconset"
    iconutil -c icns "$iconset" -o "$CONTENTS_DIR/Resources/AppIcon.icns"
)

cd "$ROOT_DIR"

if [[ "$DMG_ONLY" != "1" ]]; then
    echo "Building Crank release binary with $BLOOD_BIN..."
    rm -rf "$BUNDLE_DIR"
    mkdir -p "$MACOS_DIR" "$CONTENTS_DIR/Resources"
    "$BLOOD_BIN" build crank.main --release -o "$MACOS_DIR/$APP_NAME"
    cp "$ROOT_DIR/packaging/Info.plist" "$CONTENTS_DIR/Info.plist"
    build_icon

    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$CONTENTS_DIR/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$CONTENTS_DIR/Info.plist"

    xattr -cr "$BUNDLE_DIR"

    SIGN_ARGS=(--force --options runtime --sign "$CODESIGN_IDENTITY")
    [[ "$CODESIGN_IDENTITY" != "-" ]] && SIGN_ARGS+=(--timestamp)
    codesign "${SIGN_ARGS[@]}" "$BUNDLE_DIR"
    codesign --verify --strict --verbose=2 "$BUNDLE_DIR"

    echo "Built $BUNDLE_DIR (version $VERSION, build $BUILD_NUMBER)"
fi

if [[ "$CREATE_DMG" == "1" ]]; then
    if [[ ! -d "$BUNDLE_DIR" ]]; then
        echo "Missing $BUNDLE_DIR; run without --dmg-only first" >&2
        exit 1
    fi

    DMG_PATH="$DIST_DIR/${APP_NAME}-${VERSION}-arm64.dmg"
    STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/crank-dmg.XXXXXX")"
    trap 'rm -rf "$STAGE_DIR"' EXIT

    ditto "$BUNDLE_DIR" "$STAGE_DIR/${APP_NAME}.app"
    ln -s /Applications "$STAGE_DIR/Applications"

    rm -f "$DMG_PATH"
    for attempt in 1 2 3; do
        if hdiutil create \
            -volname "$DISPLAY_NAME" \
            -srcfolder "$STAGE_DIR" \
            -ov \
            -format UDZO \
            "$DMG_PATH"; then
            break
        fi
        if [[ "$attempt" -eq 3 ]]; then
            echo "hdiutil create failed after 3 attempts" >&2
            exit 1
        fi
        echo "hdiutil create failed (attempt $attempt/3); retrying..." >&2
        rm -f "$DMG_PATH"
        sleep 2
    done

    if [[ "$CODESIGN_IDENTITY" != "-" ]]; then
        codesign --force --timestamp --sign "$CODESIGN_IDENTITY" "$DMG_PATH"
        codesign --verify --verbose=2 "$DMG_PATH"
    fi

    echo "Packaged $DMG_PATH"
else
    echo "Run with: open \"$BUNDLE_DIR\""
fi
