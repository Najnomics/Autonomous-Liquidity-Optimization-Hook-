#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET=300
COUNT=$(git -C "$ROOT_DIR" rev-list --count HEAD)

if [[ "$COUNT" -ne "$TARGET" ]]; then
  echo "commit-count-check: expected $TARGET commits, found $COUNT"
  if [[ "${STRICT:-0}" == "1" ]]; then
    exit 1
  fi
  exit 0
fi

echo "commit-count-check: ok ($COUNT)"
