# Autonomous Liquidity Optimization Hook - Architecture Spec

## 1. Objective
Design a deterministic, onchain autonomous LP manager for Uniswap v4 using Reactive callbacks.

System goal:
- Observe Uniswap v4 pool state in-hook.
- Emit gas-efficient telemetry.
- Evaluate deterministic regime logic in Reactive `react(LogRecord)`.
- Execute authenticated callback-driven rebalances on destination chain.

## 2. Source of Truth
Primary references:
- `context/reactive/**` (Reactive interfaces, subscription/callback model, callback proxy semantics)
- `context/uniswap_docs/**` (v4 hooks, PoolManager flow, permissions bits, BaseHook)

## 3. Scope
Included:
- Uniswap v4 hook telemetry emission (`beforeSwap`, `afterSwap` enabled)
- Strategy manager with deterministic config and strategy-owned position
- Callback-authenticated rebalance executor
- Reactive strategy evaluator with subscription + callback payload emission
- Foundry tests (unit + integration callback simulation)
- Frontend demo dashboard and timeline

Excluded for this iteration:
- Multi-pool optimization
- Cross-pool portfolio optimizer
- Oracle-based TWAP oracle feeds (explicitly not required)

## 4. Architecture
```mermaid
flowchart LR
    A[Origin: Uniswap v4 PoolManager] --> B[LiquidityOptimizationHook]
    B -->|TelemetryEmitted| C[Reactive Network Contract]
    C -->|Callback event| D[Callback Proxy]
    D --> E[RebalanceExecutor]
    E --> F[StrategyManager]
    F --> G[Uniswap v4 PositionManager]
```

### Trust boundaries
- Hook trust: only `PoolManager` can invoke entrypoints via `BaseHook`.
- Reactive trust: `react(LogRecord)` only processes expected topic + pool filter.
- Destination trust: `RebalanceExecutor` validates callback proxy and ReactVM allowlist.

## 5. Rebalance Lifecycle
```mermaid
sequenceDiagram
    participant Swapper
    participant PM as PoolManager
    participant Hook as LiquidityOptimizationHook
    participant RC as LiquidityOptimizationReactive
    participant CP as CallbackProxy
    participant EX as RebalanceExecutor
    participant SM as StrategyManager

    Swapper->>PM: swap(...)
    PM->>Hook: beforeSwap(...)
    PM->>Hook: afterSwap(...)
    Hook-->>RC: TelemetryEmitted(poolId,tick,ewma,...)
    RC->>RC: classify regime + compute target range
    RC-->>CP: Callback(payload starts with address reactVM placeholder)
    CP->>EX: rebalance(reactVM,poolId,lower,upper,nonce,extra)
    EX->>SM: executeRebalance(...)
    SM->>SM: cooldown + tick movement + nonce checks
    SM-->>PM: position adjustments via PositionManager
```

## 6. Component Interaction
```mermaid
graph TD
    H[Hook State<br/>lastTick, EWMA, sampleCount] --> R[Reactive Window<br/>lastDecisionTime,lastNonce,lastRange]
    R --> X[Executor Auth
callbackProxy + reactVM allowlist]
    X --> S[Strategy Window
lastRebalanceTime,lastRebalanceTick]
    S --> P[Position State
tokenId, lowerTick, upperTick, liquidity]
```

## 7. Strategy Definition
Deterministic baseline: volatility-adaptive range with anti-thrashing controls.

Telemetry metric:
- `absTickDelta_t = |tick_t - tick_{t-1}|`
- `EWMA_t = ((10000-a)*EWMA_{t-1} + a*absTickDelta_t)/10000`

Regime classification:
- `LOW` if `EWMA <= lowVolThreshold`
- `HIGH` if `EWMA >= highVolThreshold`
- `MID` otherwise

Range mapping:
- `LOW -> lowVolWidth`
- `MID -> baseRangeWidth`
- `HIGH -> highVolWidth`

Centering:
- center at current tick
- snap lower/upper to tick spacing grid

Execution gates:
- cooldown: `block.timestamp >= lastRebalanceTime + cooldownSeconds`
- movement: `|tick_now - lastRebalanceTick| >= tickMoveThreshold`

## 8. Core Data Structures
`StrategyConfig`
- `poolId`
- `baseRangeWidth`, `lowVolWidth`, `highVolWidth`
- `tickMoveThreshold`
- `cooldownSeconds`
- `maxRebalanceGas`
- `lowVolThreshold`, `highVolThreshold`

`TelemetryWindow`
- `lastTick`
- `rollingAbsTickDelta`
- `sampleCount`
- `lastRebalanceTime`
- `lastRebalanceTick`

`RebalancePlan`
- `newLowerTick`
- `newUpperTick`
- `reasonRegime`
- `nonce`

## 9. Security Model
Implemented controls:
- callback authenticity: `msg.sender == callbackProxy`
- ReactVM authenticity: allowlist gate in executor
- replay protection: nonce monotonicity in strategy manager
- idempotency: replayed callbacks safely skipped
- reentrancy protections on destination components
- pausable safety controls
- bounds checks: tick spacing and range validation
- anti-thrashing: cooldown + min movement

Threats covered:
- spoofed callback sender
- spoofed reactVM
- replayed callback payloads
- rebalance thrash/grief loops
- single-swap manipulation pressure mitigated by cooldown + movement thresholds

Residual risk:
- short-window manipulation still possible in low-liquidity pools
- deterministic policy may underperform against fast regime shifts
- share accounting is simplified in this hackathon implementation

## 10. Deployment Topology
- Local: Anvil with deployed v4 artifacts
- Sepolia: destination callbacks via Sepolia callback proxy
- Reactive Lasna: subscription and callback emission network

## 11. Assumptions / TBD
- `context/uniswap` path is represented by `context/uniswap_docs` in this repository.
- Exact production callback proxy addresses are chain-dependent and environment-configured.
- For strict pinning requirement `3779387`, `v4-periphery` is pinned to `3779387...` and `v4-core` is pinned to the revision referenced by that periphery lock (`59d3ecf...`).
- Full production share accounting (including active LP mark-to-market) is marked for future hardening.
