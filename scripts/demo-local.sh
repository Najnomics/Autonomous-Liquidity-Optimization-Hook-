#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cat <<'EOF'
[demo-local] What The Demo Is Supposed To Show
[demo-local] Your demo should prove that the full autonomous lifecycle works, not just isolated contracts.
[demo-local]
[demo-local] 1) A swap happens in the pool.
[demo-local] 2) Hook emits telemetry.
[demo-local] 3) Reactive receives log, updates regime/window, decides target range.
[demo-local] 4) Reactive emits callback payload.
[demo-local] 5) Executor validates callback authenticity and nonce.
[demo-local] 6) StrategyManager repositions liquidity range.
[demo-local] 7) Events and state show that the range moved correctly.
[demo-local]
[demo-local] Main story: swap-driven, event-driven, authenticated autonomous rebalance.
[demo-local] Note: local flow uses callback simulation harness.
EOF

(
  cd "$ROOT_DIR/contracts"
  forge test --match-test testEndToEndRangesMoveViaCallbackSimulation -vv
)
