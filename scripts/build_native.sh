#!/usr/bin/env bash
# Build dkaraush/tinyasr with --features c-api for the host, Android, and iOS.
# Usage:
#   scripts/build_native.sh              # host library
#   scripts/build_native.sh android      # Android ABIs (needs NDK + cargo-ndk)
#   scripts/build_native.sh ios          # iOS xcframework (macOS + Xcode)
#   scripts/build_native.sh all
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC_DIR="${TINYASR_SRC:-$ROOT/third_party/tinyasr}"
OUT_DIR="${TINYASR_OUT:-$ROOT/native-out}"
REPO_URL="${TINYASR_REPO:-https://github.com/dkaraush/tinyasr.git}"
TARGET="${1:-host}"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "missing required tool: $1" >&2
    exit 1
  }
}

clone_src() {
  if [[ ! -f "$SRC_DIR/Cargo.toml" ]]; then
    mkdir -p "$(dirname "$SRC_DIR")"
    git clone --depth 1 "$REPO_URL" "$SRC_DIR"
  fi
}

build_cdylib() {
  local target_triple="${1:-}"
  local dest="$2"
  mkdir -p "$dest"
  pushd "$SRC_DIR" >/dev/null
  if [[ -n "$target_triple" ]]; then
    cargo rustc --release --features c-api --target "$target_triple" --crate-type cdylib
    local produced="target/${target_triple}/release/libtinyasr.so"
    if [[ ! -f "$produced" ]]; then
      produced="target/${target_triple}/release/libtinyasr.dylib"
    fi
    cp "$produced" "$dest/"
  else
    cargo rustc --release --features c-api --crate-type cdylib
    if [[ -f target/release/libtinyasr.so ]]; then
      cp target/release/libtinyasr.so "$dest/"
    elif [[ -f target/release/libtinyasr.dylib ]]; then
      cp target/release/libtinyasr.dylib "$dest/"
    else
      echo "cdylib was not produced" >&2
      exit 1
    fi
  fi
  popd >/dev/null
}

build_static() {
  local target_triple="$1"
  local dest="$2"
  mkdir -p "$dest"
  pushd "$SRC_DIR" >/dev/null
  cargo build --release --features c-api --target "$target_triple"
  cp "target/${target_triple}/release/libtinyasr.a" "$dest/"
  popd >/dev/null
}

build_host() {
  need cargo
  need rustc
  clone_src
  echo "==> host cdylib"
  build_cdylib "" "$OUT_DIR/host"
  echo "wrote $OUT_DIR/host"
}

build_android() {
  need cargo
  need rustup
  clone_src
  if ! command -v cargo-ndk >/dev/null 2>&1; then
    cargo install cargo-ndk
  fi
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  # TinyASR uses NEON assembly on 32-bit ARM Android; rustc leaves NEON off by default.
  export CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS="${CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS:+$CARGO_TARGET_ARMV7_LINUX_ANDROIDEABI_RUSTFLAGS }-C target-feature=+neon"
  # Indexed pairs keep this loop working on macOS /bin/bash 3.2.
  local triples=(aarch64-linux-android armv7-linux-androideabi x86_64-linux-android)
  local abis=(arm64-v8a armeabi-v7a x86_64)
  local i triple abi dest
  for i in "${!triples[@]}"; do
    triple="${triples[$i]}"
    abi="${abis[$i]}"
    echo "==> Android $triple ($abi)"
    dest="$OUT_DIR/android/$abi"
    mkdir -p "$dest"
    pushd "$SRC_DIR" >/dev/null
    cargo ndk -t "$abi" --platform 24 -- rustc --release --features c-api --crate-type cdylib
    cp "target/${triple}/release/libtinyasr.so" "$dest/libtinyasr.so"
    popd >/dev/null
    mkdir -p "$ROOT/android/src/main/jniLibs/$abi"
    cp "$dest/libtinyasr.so" "$ROOT/android/src/main/jniLibs/$abi/libtinyasr.so"
  done
}

build_ios() {
  need cargo
  need rustup
  need xcodebuild
  clone_src
  rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
  echo "==> iOS device arm64"
  build_static aarch64-apple-ios "$OUT_DIR/ios/aarch64-apple-ios"
  echo "==> iOS simulator arm64"
  build_static aarch64-apple-ios-sim "$OUT_DIR/ios/aarch64-apple-ios-sim"
  echo "==> iOS simulator x86_64"
  build_static x86_64-apple-ios "$OUT_DIR/ios/x86_64-apple-ios"

  local sim_fat="$OUT_DIR/ios/libtinyasr-sim.a"
  lipo -create \
    "$OUT_DIR/ios/aarch64-apple-ios-sim/libtinyasr.a" \
    "$OUT_DIR/ios/x86_64-apple-ios/libtinyasr.a" \
    -output "$sim_fat"

  local xc="$OUT_DIR/TinyASR.xcframework"
  rm -rf "$xc"
  xcodebuild -create-xcframework \
    -library "$OUT_DIR/ios/aarch64-apple-ios/libtinyasr.a" -headers "$SRC_DIR/include" \
    -library "$sim_fat" -headers "$SRC_DIR/include" \
    -output "$xc"
  rm -rf "$ROOT/ios/TinyASR.xcframework"
  cp -R "$xc" "$ROOT/ios/TinyASR.xcframework"
  echo "wrote $ROOT/ios/TinyASR.xcframework"
}

case "$TARGET" in
  host) build_host ;;
  android) build_android ;;
  ios) build_ios ;;
  all)
    build_host
    build_android
    if [[ "$(uname -s)" == "Darwin" ]]; then
      build_ios
    fi
    ;;
  *)
    echo "usage: $0 [host|android|ios|all]" >&2
    exit 1
    ;;
esac
