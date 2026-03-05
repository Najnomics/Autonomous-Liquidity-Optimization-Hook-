#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PIN_FORGE_STD="8bbcf6e3f8f62f419e5429a0bd89331c85c37824"
PIN_HOOKMATE="33408fbc15e083eb0bc4205fa37cb6ba0a926f44"
PIN_V4_CORE="59d3ecf53afa9264a16bba0e38f4c5d2231f80bc"
PIN_V4_PERIPHERY="3779387e5d296f39df543d23524b050f89a62917"

require_clean_submodule_checkout() {
  local path="$1"
  local expected="$2"
  local actual

  actual="$(git -C "$ROOT_DIR/$path" rev-parse HEAD)"
  if [[ "$actual" != "$expected" ]]; then
    echo "error: $path at $actual, expected $expected" >&2
    exit 1
  fi
}

ensure_lib_link() {
  local package="$1"
  local link_path="$ROOT_DIR/$package/lib"
  local expected_target="../lib"

  if [[ -L "$link_path" ]]; then
    local actual_target
    actual_target="$(readlink "$link_path")"
    if [[ "$actual_target" != "$expected_target" ]]; then
      rm "$link_path"
      ln -s "$expected_target" "$link_path"
    fi
    return
  fi

  if [[ -e "$link_path" ]]; then
    echo "error: $package/lib exists and is not a symlink. expected -> $expected_target" >&2
    exit 1
  fi

  ln -s "$expected_target" "$link_path"
}

echo "syncing git submodule metadata..."
git -C "$ROOT_DIR" submodule sync --recursive

echo "initializing submodules..."
git -C "$ROOT_DIR" submodule update --init --recursive

echo "pinning top-level dependencies..."
git -C "$ROOT_DIR/lib/forge-std" fetch --quiet origin "$PIN_FORGE_STD"
git -C "$ROOT_DIR/lib/forge-std" checkout --quiet -f "$PIN_FORGE_STD"

git -C "$ROOT_DIR/lib/hookmate" fetch --quiet origin "$PIN_HOOKMATE"
git -C "$ROOT_DIR/lib/hookmate" checkout --quiet -f "$PIN_HOOKMATE"

git -C "$ROOT_DIR/lib/v4-core" fetch --quiet origin "$PIN_V4_CORE"
git -C "$ROOT_DIR/lib/v4-core" checkout --quiet -f "$PIN_V4_CORE"

git -C "$ROOT_DIR/lib/v4-periphery" fetch --quiet origin "$PIN_V4_PERIPHERY"
git -C "$ROOT_DIR/lib/v4-periphery" checkout --quiet -f "$PIN_V4_PERIPHERY"
git -C "$ROOT_DIR/lib/v4-periphery" submodule update --init --recursive

echo "verifying pinned revisions..."
require_clean_submodule_checkout "lib/forge-std" "$PIN_FORGE_STD"
require_clean_submodule_checkout "lib/hookmate" "$PIN_HOOKMATE"
require_clean_submodule_checkout "lib/v4-core" "$PIN_V4_CORE"
require_clean_submodule_checkout "lib/v4-periphery" "$PIN_V4_PERIPHERY"

# Keep both v4-core trees in lockstep to avoid transitive drift.
require_clean_submodule_checkout "lib/v4-periphery/lib/v4-core" "$PIN_V4_CORE"

echo "linking package-level lib directories..."
ensure_lib_link "contracts"
ensure_lib_link "reactive"

echo "bootstrap complete"
