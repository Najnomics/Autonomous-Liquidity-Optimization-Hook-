#!/usr/bin/env bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

PIN_FORGE_STD="8bbcf6e3f8f62f419e5429a0bd89331c85c37824"
PIN_HOOKMATE="33408fbc15e083eb0bc4205fa37cb6ba0a926f44"
PIN_V4_CORE="59d3ecf53afa9264a16bba0e38f4c5d2231f80bc"
PIN_V4_PERIPHERY="3779387e5d296f39df543d23524b050f89a62917"

assert_rev() {
  local path="$1"
  local expected="$2"
  local actual
  actual="$(git -C "$ROOT_DIR/$path" rev-parse HEAD)"
  if [[ "$actual" != "$expected" ]]; then
    echo "error: revision mismatch for $path" >&2
    echo "  expected: $expected" >&2
    echo "  actual:   $actual" >&2
    exit 1
  fi
}

assert_lock_pin() {
  local lock_path="$1"
  local needle="$2"
  if ! grep -q "$needle" "$ROOT_DIR/$lock_path"; then
    echo "error: $lock_path is not pinned to $needle" >&2
    exit 1
  fi
}

assert_link_target() {
  local rel_path="$1"
  local expected="$2"
  local abs_path="$ROOT_DIR/$rel_path"

  if [[ ! -L "$abs_path" ]]; then
    echo "error: $rel_path must be a symlink to $expected" >&2
    exit 1
  fi

  local actual
  actual="$(readlink "$abs_path")"
  if [[ "$actual" != "$expected" ]]; then
    echo "error: $rel_path points to $actual, expected $expected" >&2
    exit 1
  fi
}

if [[ ! -d "$ROOT_DIR/lib/v4-periphery/.git" && ! -f "$ROOT_DIR/lib/v4-periphery/.git" ]]; then
  echo "error: submodules are not initialized. Run ./scripts/bootstrap.sh first." >&2
  exit 1
fi

assert_rev "lib/forge-std" "$PIN_FORGE_STD"
assert_rev "lib/hookmate" "$PIN_HOOKMATE"
assert_rev "lib/v4-core" "$PIN_V4_CORE"
assert_rev "lib/v4-periphery" "$PIN_V4_PERIPHERY"
assert_rev "lib/v4-periphery/lib/v4-core" "$PIN_V4_CORE"

assert_lock_pin "foundry.lock" "$PIN_V4_PERIPHERY"
assert_lock_pin "foundry.lock" "$PIN_V4_CORE"
assert_lock_pin "contracts/foundry.lock" "$PIN_V4_PERIPHERY"
assert_lock_pin "contracts/foundry.lock" "$PIN_V4_CORE"

assert_link_target "contracts/lib" "../lib"
assert_link_target "reactive/lib" "../lib"

echo "dependency pins verified"
