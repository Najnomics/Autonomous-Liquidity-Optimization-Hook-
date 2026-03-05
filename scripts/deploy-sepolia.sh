#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Load root first, then package-local overrides if present.
if [[ -f "$ROOT_DIR/.env" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT_DIR/.env"
fi

if [[ -f "$ROOT_DIR/contracts/.env" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT_DIR/contracts/.env"
fi

# Normalize env names so root .env and contracts/.env are both supported.
PRIVATE_KEY="${PRIVATE_KEY:-${SEPOLIA_PRIVATE_KEY:-}}"
POOL_MANAGER="${POOL_MANAGER:-${POOL_MANAGER_ADDRESS:-}}"
POSITION_MANAGER="${POSITION_MANAGER:-${POSITION_MANAGER_ADDRESS:-}}"
PERMIT2="${PERMIT2:-${PERMIT2_ADDRESS:-}}"
TOKEN0="${TOKEN0:-${TOKEN0_ADDRESS:-}}"
TOKEN1="${TOKEN1:-${TOKEN1_ADDRESS:-}}"
CALLBACK_PROXY="${CALLBACK_PROXY:-${CALLBACK_PROXY_ADDRESS:-${DESTINATION_CALLBACK_PROXY_ADDR:-}}}"
SEPOLIA_CHAIN_ID="${SEPOLIA_CHAIN_ID:-84532}"

if [[ -z "${SEPOLIA_RPC_URL:-}" || -z "${PRIVATE_KEY:-}" ]]; then
  echo "[deploy-sepolia] SEPOLIA_RPC_URL or PRIVATE_KEY missing; dry-run only."
  exit 0
fi

required=(POOL_MANAGER POSITION_MANAGER PERMIT2 TOKEN0 TOKEN1 CALLBACK_PROXY)
for var in "${required[@]}"; do
  if [[ -z "${!var:-}" ]]; then
    echo "[deploy-sepolia] $var missing; dry-run only."
    exit 0
  fi
done

# Export normalized values for Forge vm.env* lookups.
export PRIVATE_KEY
export POOL_MANAGER
export POSITION_MANAGER
export PERMIT2
export TOKEN0
export TOKEN1
export CALLBACK_PROXY

(
  cd "$ROOT_DIR/contracts"
  echo "[deploy-sepolia] broadcasting Deploy.s.sol to chain ${SEPOLIA_CHAIN_ID}"
  forge script script/Deploy.s.sol --rpc-url "$SEPOLIA_RPC_URL" --private-key "$PRIVATE_KEY" --broadcast
)

RUN_FILE="$ROOT_DIR/contracts/broadcast/Deploy.s.sol/${SEPOLIA_CHAIN_ID}/run-latest.json"
if [[ -f "$RUN_FILE" ]]; then
  echo "[deploy-sepolia] broadcast artifacts: $RUN_FILE"
fi
