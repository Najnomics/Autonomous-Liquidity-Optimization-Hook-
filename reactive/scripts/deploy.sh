#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR/reactive"

# Load root first, then reactive-local overrides if present.
if [[ -f "$ROOT_DIR/.env" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT_DIR/.env"
fi

if [[ -f .env ]]; then
  # shellcheck source=/dev/null
  source .env
fi

# Normalize keys and constructor inputs.
REACTIVE_EXPLORER_TX_BASE="${REACTIVE_EXPLORER_TX_BASE:-https://lasna.reactscan.net/tx/}"
REACTIVE_CHAIN_ID="${REACTIVE_CHAIN_ID:-5318007}"
ORIGIN_CHAIN_ID="${ORIGIN_CHAIN_ID:-84532}"
DESTINATION_CHAIN_ID="${DESTINATION_CHAIN_ID:-84532}"
HOOK_ADDRESS="${HOOK_ADDRESS:-${DEPLOYED_HOOK_ADDRESS:-}}"
EXECUTOR_ADDRESS="${EXECUTOR_ADDRESS:-${DEPLOYED_REBALANCE_EXECUTOR_ADDRESS:-}}"
POOL_ID="${POOL_ID:-${STRATEGY_POOL_ID:-0x24a9d49fee23a732626af9c62262fef71d13f061a27b8b2d053c6e29f9a136c1}}"
TICK_SPACING="${TICK_SPACING:-60}"
LOW_VOL_THRESHOLD="${LOW_VOL_THRESHOLD:-10}"
HIGH_VOL_THRESHOLD="${HIGH_VOL_THRESHOLD:-40}"
LOW_VOL_WIDTH="${LOW_VOL_WIDTH:-180}"
MID_VOL_WIDTH="${MID_VOL_WIDTH:-300}"
HIGH_VOL_WIDTH="${HIGH_VOL_WIDTH:-900}"
MIN_TICK_MOVE="${MIN_TICK_MOVE:-60}"
COOLDOWN_SECONDS="${COOLDOWN_SECONDS:-300}"
CALLBACK_GAS_LIMIT="${CALLBACK_GAS_LIMIT:-1200000}"
REACTIVE_DEPLOY_VALUE="${REACTIVE_DEPLOY_VALUE:-0.1ether}"
ACTIVATE_SUBSCRIPTIONS_AFTER_DEPLOY="${ACTIVATE_SUBSCRIPTIONS_AFTER_DEPLOY:-true}"
COVER_DEBT_BEFORE_ACTIVATE="${COVER_DEBT_BEFORE_ACTIVATE:-true}"
REQUIRE_HEALTHY_SUBSCRIPTIONS="${REQUIRE_HEALTHY_SUBSCRIPTIONS:-true}"

if [[ -z "${REACTIVE_PRIVATE_KEY:-}" || -z "${REACTIVE_RPC_URL:-}" ]]; then
  echo "[reactive] REACTIVE_PRIVATE_KEY or REACTIVE_RPC_URL missing; dry-run only."
  echo "[reactive] Populate .env/reactive/.env and rerun to broadcast."
  exit 0
fi

required=(HOOK_ADDRESS EXECUTOR_ADDRESS POOL_ID ORIGIN_CHAIN_ID DESTINATION_CHAIN_ID)
for var in "${required[@]}"; do
  if [[ -z "${!var:-}" ]]; then
    echo "[reactive] $var missing; dry-run only."
    echo "[reactive] expected constructor env vars for LiquidityOptimizationReactive."
    exit 0
  fi
done

if [[ "$POOL_ID" != 0x* ]]; then
  echo "[reactive] POOL_ID must be bytes32 hex string (0x...)."
  exit 0
fi

bool_from_env() {
  local raw="${1:-}"
  local normalized
  normalized="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
  case "$normalized" in
    1|true|yes|y|on) echo "true" ;;
    *) echo "false" ;;
  esac
}

to_dec() {
  local value="$1"
  if [[ "$value" == 0x* ]]; then
    cast --to-dec "$value"
  else
    echo "$value"
  fi
}

print_tx_url() {
  local label="$1"
  local output="$2"
  local tx_hash
  tx_hash="$(printf '%s\n' "$output" | sed -n 's/^transactionHash[[:space:]]*//p' | tail -n1)"
  if [[ -z "$tx_hash" ]]; then
    tx_hash="$(printf '%s\n' "$output" | sed -n 's/^Transaction hash:[[:space:]]*//p' | tail -n1)"
  fi
  if [[ -n "$tx_hash" ]]; then
    echo "[reactive] $label tx: $tx_hash"
    echo "[reactive] $label tx url: ${REACTIVE_EXPLORER_TX_BASE}${tx_hash}"
  fi
}

get_system_debt() {
  cast call "$1" "systemDebt()(uint256)" --rpc-url "$REACTIVE_RPC_URL"
}

get_subscriptions_active() {
  cast call "$1" "subscriptionsActive()(bool)" --rpc-url "$REACTIVE_RPC_URL" | tr -d '[:space:]'
}

print_health() {
  local target="$1"
  local active expected balance debt debt_dec covered
  active="$(get_subscriptions_active "$target")"
  expected="$(cast call "$target" "expectedSubscriptionCount()(uint256)" --rpc-url "$REACTIVE_RPC_URL")"
  balance="$(cast balance "$target" --rpc-url "$REACTIVE_RPC_URL")"
  debt="$(get_system_debt "$target")"
  debt_dec="$(to_dec "$debt")"
  covered="false"
  if (( balance >= debt_dec )); then
    covered="true"
  fi
  echo "[reactive] health.subscriptionsActive: $active"
  echo "[reactive] health.expectedSubscriptionCount: $expected"
  echo "[reactive] health.contractBalanceWei: $balance"
  echo "[reactive] health.systemDebtWei: $debt_dec"
  echo "[reactive] health.debtCovered: $covered"
}

ACTIVATE_SUBSCRIPTIONS_AFTER_DEPLOY="$(bool_from_env "$ACTIVATE_SUBSCRIPTIONS_AFTER_DEPLOY")"
COVER_DEBT_BEFORE_ACTIVATE="$(bool_from_env "$COVER_DEBT_BEFORE_ACTIVATE")"
REQUIRE_HEALTHY_SUBSCRIPTIONS="$(bool_from_env "$REQUIRE_HEALTHY_SUBSCRIPTIONS")"

echo "[reactive] build"
forge build

REACTIVE_CONFIG="(${ORIGIN_CHAIN_ID},${DESTINATION_CHAIN_ID},${HOOK_ADDRESS},${EXECUTOR_ADDRESS},${POOL_ID},${TICK_SPACING},${LOW_VOL_THRESHOLD},${HIGH_VOL_THRESHOLD},${LOW_VOL_WIDTH},${MID_VOL_WIDTH},${HIGH_VOL_WIDTH},${MIN_TICK_MOVE},${COOLDOWN_SECONDS},${CALLBACK_GAS_LIMIT})"

echo "[reactive] deploy via forge create (chain ${REACTIVE_CHAIN_ID})"
unset FOUNDRY_DRY_RUN
unset DRY_RUN
CREATE_OUT="$(
forge create --broadcast src/LiquidityOptimizationReactive.sol:LiquidityOptimizationReactive \
  --rpc-url "$REACTIVE_RPC_URL" \
  --private-key "$REACTIVE_PRIVATE_KEY" \
  --value "$REACTIVE_DEPLOY_VALUE" \
  --constructor-args "$REACTIVE_CONFIG" \
  --chain "$REACTIVE_CHAIN_ID"
)"

echo "$CREATE_OUT"

TX_HASH="$(printf '%s\n' "$CREATE_OUT" | sed -n 's/^Transaction hash:[[:space:]]*//p' | tail -n1)"
DEPLOYED_ADDR="$(printf '%s\n' "$CREATE_OUT" | sed -n 's/^Deployed to:[[:space:]]*//p' | tail -n1)"
if [[ -n "$DEPLOYED_ADDR" ]]; then
  echo "[reactive] deployed contract: $DEPLOYED_ADDR"
fi
if [[ -n "$TX_HASH" ]]; then
  echo "[reactive] tx: $TX_HASH"
  echo "[reactive] tx url: ${REACTIVE_EXPLORER_TX_BASE}${TX_HASH}"
fi

if [[ -z "$DEPLOYED_ADDR" ]]; then
  echo "[reactive] could not parse deployed contract address; aborting."
  exit 1
fi

if [[ "$COVER_DEBT_BEFORE_ACTIVATE" == "true" ]]; then
  current_debt="$(to_dec "$(get_system_debt "$DEPLOYED_ADDR")")"
  if (( current_debt > 0 )); then
    echo "[reactive] debt detected ($current_debt wei); calling coverDebt()"
    COVER_OUT="$(
      cast send "$DEPLOYED_ADDR" "coverDebt()" \
        --rpc-url "$REACTIVE_RPC_URL" \
        --private-key "$REACTIVE_PRIVATE_KEY" \
        --chain "$REACTIVE_CHAIN_ID"
    )"
    echo "$COVER_OUT"
    print_tx_url "coverDebt" "$COVER_OUT"
  else
    echo "[reactive] debt is zero; skipping coverDebt()."
  fi
fi

if [[ "$ACTIVATE_SUBSCRIPTIONS_AFTER_DEPLOY" == "true" ]]; then
  echo "[reactive] activating subscriptions"
  ACTIVATE_OUT="$(
    cast send "$DEPLOYED_ADDR" "activateSubscriptions()" \
      --rpc-url "$REACTIVE_RPC_URL" \
      --private-key "$REACTIVE_PRIVATE_KEY" \
      --chain "$REACTIVE_CHAIN_ID"
  )"
  echo "$ACTIVATE_OUT"
  print_tx_url "activateSubscriptions" "$ACTIVATE_OUT"
fi

print_health "$DEPLOYED_ADDR"

if [[ "$REQUIRE_HEALTHY_SUBSCRIPTIONS" == "true" ]]; then
  final_active="$(get_subscriptions_active "$DEPLOYED_ADDR")"
  final_balance="$(cast balance "$DEPLOYED_ADDR" --rpc-url "$REACTIVE_RPC_URL")"
  final_debt="$(to_dec "$(get_system_debt "$DEPLOYED_ADDR")")"

  if [[ "$final_active" != "true" ]]; then
    echo "[reactive] subscriptions are inactive; failing deployment."
    exit 1
  fi

  if (( final_balance < final_debt )); then
    echo "[reactive] system debt is not covered; failing deployment."
    exit 1
  fi
fi
