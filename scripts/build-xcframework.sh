#!/usr/bin/env bash
# Builds VeloceCore.xcframework from the Rust crate in rust/.
#
# Usage: scripts/build-xcframework.sh [--zip]
#
# With --zip, also writes VeloceCore.xcframework.zip and prints its SwiftPM
# checksum on the last line of output.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUST_DIR="$ROOT/rust"
BUILD_DIR="$ROOT/.build/xcframework"
OUTPUT="$ROOT/VeloceCore.xcframework"
LIB="libveloce_core.a"

# Keep these in sync with `platforms` in Package.swift.
export IPHONEOS_DEPLOYMENT_TARGET=15.0
export MACOSX_DEPLOYMENT_TARGET=12.0

TARGETS=(
  aarch64-apple-ios
  aarch64-apple-ios-sim
  x86_64-apple-ios
  aarch64-apple-darwin
  x86_64-apple-darwin
  aarch64-apple-ios-macabi
  x86_64-apple-ios-macabi
)

# rust-toolchain.toml installs the toolchain and targets on first use.

for target in "${TARGETS[@]}"; do
  echo "==> cargo build --target $target"
  cargo build --manifest-path "$RUST_DIR/Cargo.toml" --release --locked --target "$target"
done

rm -rf "$BUILD_DIR" "$OUTPUT"
mkdir -p "$BUILD_DIR/headers/VeloceCore"
cp "$RUST_DIR/include/veloce_core.h" "$RUST_DIR/include/module.modulemap" "$BUILD_DIR/headers/VeloceCore/"

artifact() { echo "$RUST_DIR/target/$1/release/$LIB"; }

fat() {
  local name=$1; shift
  mkdir -p "$BUILD_DIR/$name"
  lipo -create "$@" -output "$BUILD_DIR/$name/$LIB"
  # Drop debug info and local symbols carried in by the prebuilt Rust std.
  strip -S -x "$BUILD_DIR/$name/$LIB"
}

fat ios           "$(artifact aarch64-apple-ios)"
fat ios-simulator "$(artifact aarch64-apple-ios-sim)" "$(artifact x86_64-apple-ios)"
fat macos         "$(artifact aarch64-apple-darwin)"  "$(artifact x86_64-apple-darwin)"
fat maccatalyst   "$(artifact aarch64-apple-ios-macabi)" "$(artifact x86_64-apple-ios-macabi)"

args=()
for slice in ios ios-simulator macos maccatalyst; do
  args+=(-library "$BUILD_DIR/$slice/$LIB" -headers "$BUILD_DIR/headers")
done

echo "==> xcodebuild -create-xcframework"
xcodebuild -create-xcframework "${args[@]}" -output "$OUTPUT" >/dev/null
echo "Built $OUTPUT"

if [[ "${1:-}" == "--zip" ]]; then
  rm -f "$OUTPUT.zip"
  (cd "$ROOT" && ditto -c -k --sequesterRsrc --keepParent VeloceCore.xcframework VeloceCore.xcframework.zip)
  echo "Built $OUTPUT.zip"
  swift package --package-path "$ROOT" compute-checksum "$OUTPUT.zip"
fi
