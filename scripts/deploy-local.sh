#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RPC_URL="${LOCAL_RPC_URL:-http://127.0.0.1:8545}"
PRIVATE_KEY="${PRIVATE_KEY:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}"

if ! command -v cast >/dev/null 2>&1; then
  echo "[deploy-local] cast not found; skipping local deployment."
  exit 0
fi

if ! cast chain-id --rpc-url "$RPC_URL" >/dev/null 2>&1; then
  echo "[deploy-local] local RPC not available at $RPC_URL; skipping deploy."
  exit 0
fi

echo "[deploy-local] deploying local Uniswap v4 artifacts"
(
  cd "$ROOT_DIR/contracts"
  forge script script/testing/00_DeployV4.s.sol --rpc-url "$RPC_URL" --private-key "$PRIVATE_KEY" --broadcast
)

if [[ -n "${POOL_MANAGER:-}" && -n "${POSITION_MANAGER:-}" && -n "${PERMIT2:-}" && -n "${TOKEN0:-}" && -n "${TOKEN1:-}" && -n "${CALLBACK_PROXY:-}" ]]; then
  echo "[deploy-local] deploying autonomous liquidity stack"
  (
    cd "$ROOT_DIR/contracts"
    forge script script/Deploy.s.sol --rpc-url "$RPC_URL" --private-key "$PRIVATE_KEY" --broadcast
  )
else
  echo "[deploy-local] core env vars for Deploy.s.sol not set; base artifacts deployed only."
fi
