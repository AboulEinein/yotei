#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="debug"
INSTALL_APP=false
VERSION_OVERRIDE="${YOTEI_VERSION:-}"
BUILD_OVERRIDE="${YOTEI_BUILD_NUMBER:-}"
SPARKLE_PUBLIC_KEY="${YOTEI_SPARKLE_PUBLIC_KEY:-}"

usage() {
    echo "Usage: $0 [debug|release] [--install] [--version <ver>] [--build <num>]"
    echo ""
    echo "Options:"
    echo "  debug|release       SwiftPM build configuration (default: debug)"
    echo "  --install           Copy built Yotei.app to /Applications/Yotei.app"
    echo "  --version <ver>     Override CFBundleShortVersionString in bundled Info.plist"
    echo "  --build <num>       Override CFBundleVersion in bundled Info.plist"
    echo ""
    echo "Environment variables:"
    echo "  YOTEI_SIGN_IDENTITY        Codesigning identity (default: auto-detect 'Yotei Local Dev', else '-' ad-hoc)"
    echo "  YOTEI_HARDENED_RUNTIME     Set to 1 to force hardened runtime + timestamp signing"
    echo "  YOTEI_VERSION              Default for --version"
    echo "  YOTEI_BUILD_NUMBER         Default for --build"
    echo "  YOTEI_SPARKLE_PUBLIC_KEY   Sparkle EdDSA public key stamped into SUPublicEDKey"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        debug|release)
            CONFIG="$1"
            shift
            ;;
        --install)
            INSTALL_APP=true
            shift
            ;;
        --version)
            if [[ $# -lt 2 ]]; then
                echo "Error: --version requires a value" >&2
                exit 1
            fi
            VERSION_OVERRIDE="$2"
            shift 2
            ;;
        --build)
            if [[ $# -lt 2 ]]; then
                echo "Error: --build requires a value" >&2
                exit 1
            fi
            BUILD_OVERRIDE="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown argument: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ -n "${YOTEI_SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$YOTEI_SIGN_IDENTITY"
elif security find-identity -v -p codesigning 2>/dev/null | grep -Fq '"Yotei Local Dev"'; then
    SIGN_IDENTITY="Yotei Local Dev"
else
    SIGN_IDENTITY="-"
fi

codesign_item() {
    local target="$1"
    if [[ "$SIGN_IDENTITY" == "-" ]]; then
        codesign --force --sign - "$target"
    elif [[ "$SIGN_IDENTITY" == Developer\ ID\ Application:* || "${YOTEI_HARDENED_RUNTIME:-0}" == "1" ]]; then
        codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$target"
    else
        codesign --force --timestamp=none --sign "$SIGN_IDENTITY" "$target"
    fi
}

plist_set() {
    local plist="$1"
    local key="$2"
    local value="$3"
    if /usr/libexec/PlistBuddy -c "Print :$key" "$plist" >/dev/null 2>&1; then
        /usr/libexec/PlistBuddy -c "Set :$key $value" "$plist"
    else
        /usr/libexec/PlistBuddy -c "Add :$key string $value" "$plist"
    fi
}

echo "==> Building YoteiApp ($CONFIG)..."
cd "$ROOT_DIR"
swift build -c "$CONFIG" --product YoteiApp

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BIN_PATH="$BIN_DIR/YoteiApp"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "Error: built binary not found at $BIN_PATH" >&2
    exit 1
fi

SPARKLE_SRC=""
if [[ -d "$BIN_DIR/Sparkle.framework" ]]; then
    SPARKLE_SRC="$BIN_DIR/Sparkle.framework"
else
    SPARKLE_SRC="$(find "$ROOT_DIR/.build/artifacts" -type d -name "Sparkle.framework" -path "*macos*" 2>/dev/null | head -n 1 || true)"
fi
if [[ -z "$SPARKLE_SRC" || ! -d "$SPARKLE_SRC" ]]; then
    echo "Error: Sparkle.framework not found in $BIN_DIR or .build/artifacts" >&2
    exit 1
fi

APP_BUNDLE="$ROOT_DIR/build/Yotei.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
INFO_PLIST="$CONTENTS_DIR/Info.plist"

echo "==> Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$FRAMEWORKS_DIR"

cp "$BIN_PATH" "$MACOS_DIR/YoteiApp"
cp "$ROOT_DIR/Resources/Info.plist" "$INFO_PLIST"
if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
else
    echo "Warning: $ROOT_DIR/Resources/AppIcon.icns not found (run swift scripts/generate-icon.swift)" >&2
fi
chmod +x "$MACOS_DIR/YoteiApp"

# Stamp optional release metadata into the assembled bundle's Info.plist
if [[ -n "$VERSION_OVERRIDE" ]]; then
    echo "==> Stamping CFBundleShortVersionString=$VERSION_OVERRIDE..."
    plist_set "$INFO_PLIST" "CFBundleShortVersionString" "$VERSION_OVERRIDE"
fi
if [[ -n "$BUILD_OVERRIDE" ]]; then
    echo "==> Stamping CFBundleVersion=$BUILD_OVERRIDE..."
    plist_set "$INFO_PLIST" "CFBundleVersion" "$BUILD_OVERRIDE"
fi
if [[ -n "$SPARKLE_PUBLIC_KEY" ]]; then
    echo "==> Stamping SUPublicEDKey..."
    plist_set "$INFO_PLIST" "SUPublicEDKey" "$SPARKLE_PUBLIC_KEY"
fi

# Embed Sparkle.framework preserving symlinks
SPARKLE_DEST="$FRAMEWORKS_DIR/Sparkle.framework"
echo "==> Embedding Sparkle.framework..."
ditto "$SPARKLE_SRC" "$SPARKLE_DEST"

# Ensure @executable_path/../Frameworks rpath is present (idempotent)
if ! otool -l "$MACOS_DIR/YoteiApp" | grep -Fq "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/YoteiApp"
fi

# Inside-out codesigning for Sparkle 2 and Yotei.app
if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "==> Ad-hoc codesigning Sparkle.framework and $APP_BUNDLE (inside-out)..."
else
    echo "==> Codesigning Sparkle.framework and $APP_BUNDLE with identity '$SIGN_IDENTITY' (inside-out)..."
fi

SPARKLE_CURRENT_LINK="$(readlink "$SPARKLE_DEST/Versions/Current" 2>/dev/null || echo "B")"
SPARKLE_VERSION_DIR="$SPARKLE_DEST/Versions/$SPARKLE_CURRENT_LINK"

for nested in \
    "$SPARKLE_VERSION_DIR/XPCServices/Installer.xpc" \
    "$SPARKLE_VERSION_DIR/XPCServices/Downloader.xpc" \
    "$SPARKLE_VERSION_DIR/Autoupdate" \
    "$SPARKLE_VERSION_DIR/Updater.app"; do
    if [[ -e "$nested" ]]; then
        codesign_item "$nested"
    fi
done

codesign_item "$SPARKLE_DEST"
codesign_item "$APP_BUNDLE"

echo "==> Verifying codesign..."
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ "$INSTALL_APP" == true ]]; then
    DEST="/Applications/Yotei.app"
    echo "==> Installing to $DEST..."
    rm -rf "$DEST"
    ditto "$APP_BUNDLE" "$DEST"
    echo "Installed successfully: $DEST"
fi

echo ""
echo "Built successfully: $APP_BUNDLE"
echo "Launch with: open \"$APP_BUNDLE\""
