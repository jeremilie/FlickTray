#!/bin/bash
set -eu
cd "$(dirname "$0")"
export CARGO_TARGET_DIR="$PWD/target"
cargo test --offline
cargo build --offline --release
bundle="target/FlickTray.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp target/release/flicktray "$bundle/Contents/MacOS/FlickTray"
cp Info.plist "$bundle/Contents/"
if test -f Tray.icns; then cp Tray.icns "$bundle/Contents/Resources/"; fi
plutil -lint "$bundle/Contents/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
