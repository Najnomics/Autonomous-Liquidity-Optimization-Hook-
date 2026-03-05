# Autonomous Liquidity Optimization Hook

<p align="left">
  <img src="./assets/uniswap-v4-mark.svg" alt="Uniswap v4" width="28" />
  <img src="./assets/reactive-mark.svg" alt="Reactive" width="28" />
</p>

![Uniswap v4](https://img.shields.io/badge/Uniswap-v4%20Hook-ff007a)
![Reactive](https://img.shields.io/badge/Reactive-Lasna%20RVM-00b3ff)
![Base Sepolia](https://img.shields.io/badge/Network-Base%20Sepolia-0052ff)
![Forge Tests](https://img.shields.io/badge/Forge%20Tests-Passing-success)
![Coverage](https://img.shields.io/badge/Coverage-100%25-brightgreen)

## Integrations
- Uniswap v4 (hook + pool manager + position manager flow)
- Reactive Network (subscription + `react(LogRecord)` + callback transport)

Production-grade autonomous liquidity manager for Uniswap v4.

This system monitors pool telemetry from a v4 hook, computes deterministic volatility regimes on Reactive, then executes authenticated rebalances on destination without keeper bots.

## Problem
Institutional LP management is often bot-dependent.

That creates recurring operational risk:
- Keeper downtime or missed triggers
- Offchain trust assumptions
- Callback spoof/replay risk without strict authentication
- Thrashing from naive rebalance logic under volatile ticks

## Solution
This repo implements a deterministic Origin -> Reactive -> Destination architecture:
- Origin (Uniswap v4 Hook): emits swap telemetry only
- Reactive contract: subscribes to telemetry and computes rebalance decisions
- Destination executor: verifies callback authenticity (`callbackProxy` + `reactVM`) and forwards rebalance
- Strategy manager: applies safe range repositioning with nonce, cooldown, and threshold guards

## Major Components
- `contracts/src/LiquidityOptimizationHook.sol`
  - Emits telemetry from swap hooks
  - Enforces `onlyPoolManager`
- `contracts/src/StrategyManager.sol`
  - Holds strategy position state
  - Applies rebalance constraints (cooldown, min movement, nonce, bounds)
- `contracts/src/RebalanceExecutor.sol`
  - Authenticates callback sender + ReactVM allowlist
  - Forwards to strategy
- `reactive/src/LiquidityOptimizationReactive.sol`
  - Evaluates volatility-adaptive range strategy
  - Emits callback payloads
- `scripts/demo-sepolia.sh`
  - Runs full testnet lifecycle with tx URL output

## Diagrams And Flowcharts
### User Perspective Flow
```mermaid
flowchart TD
    A[LP/User starts demo] --> B[Swap on Uniswap v4 pool]
    B --> C[Hook emits TelemetryEmitted]
    C --> D[Reactive receives log via subscription]
    D --> E[Reactive computes regime and target range]
    E --> F[Reactive emits Callback payload]
    F --> G[Executor validates callbackProxy + reactVM + nonce]
    G --> H[StrategyManager executes rebalance]
    H --> I[Range moved + events + tx URLs]
```

### Architecture Flow (Subgraphs)
```mermaid
flowchart LR
    subgraph OC["Origin Chain (Base Sepolia)"]
        PM[PoolManager]
        HK[LiquidityOptimizationHook]
        EX[RebalanceExecutor]
        SM[StrategyManager]
        PM -->|swap hooks| HK
        EX -->|executeRebalance| SM
    end

    subgraph RN["Reactive Network (Lasna RVM)"]
        RC[LiquidityOptimizationReactive]
        SYS[System Contract / Subscription]
        SYS --> RC
    end

    HK -->|TelemetryEmitted logs| RC
    RC -->|Callback event payload| EX
```

### Rebalance Lifecycle Sequence
```mermaid
sequenceDiagram
    participant U as User/LP
    participant P as Pool (v4)
    participant H as Hook
    participant R as Reactive
    participant E as Executor
    participant S as StrategyManager

    U->>P: Swap
    P->>H: Hook callback
    H-->>R: TelemetryEmitted log
    R->>R: Regime + range decision
    R-->>E: Callback(reactVM, poolId, lower, upper, nonce)
    E->>E: Validate proxy + reactVM + nonce
    E->>S: executeRebalance(...)
    S-->>S: Reposition liquidity range
    S-->>U: RebalanceExecuted / RebalanceSkipped
```

## Deployed Addresses + Tx URLs
### Base Sepolia (chainId 84532)
- Hook: `0xB2508741131eFedF376f0FB0b7050AE8c6B800C0`
  - Deploy tx: https://sepolia.basescan.org/tx/0xa6b70f1f7d9940a18dab862b4f2462b2b4c609630d2309f0dca0ce2d342430de
- StrategyManager: `0xD2a9b94a4a6d322e5DFC26Dd07318a4be4f91438`
  - Deploy tx: https://sepolia.basescan.org/tx/0xc42914a5664ec242c01814bd3bd166bbb33da4db060cf163b752a1c89a602265
- RebalanceExecutor: `0xCf817e6Abe22f1693FB2FC488Fc6774A51d1F67c`
  - Deploy tx: https://sepolia.basescan.org/tx/0x800837cfa389876682b8fba407ea6a40f1b393875840c95bb2e46250b270d199

### Reactive Lasna (chainId 5318007)
- LiquidityOptimizationReactive: `0x153adecBa2E533819c0E2D4849F786243d32930E`
  - Deploy tx: https://lasna.reactscan.net/tx/0x84372c49c5da214cf1da9d995de9603c09a6c9ae152815887b5acb076ef5af2a
  - activateSubscriptions tx: https://lasna.reactscan.net/tx/0x81833b03fd8444b4077d27a5c037423b13dcbf907a2d80b1311a7ed9ed1ac5a6

## Demo Run (Script + Printed Tx URLs)
Latest successful autonomous run (2026-03-04):
- Swap approve:
  - https://sepolia.basescan.org/tx/0x4114b2e9aa045a709c4246afb1265c7ae2215428b6c1efb3566212972673ed42
- Swap (telemetry emitted):
  - https://sepolia.basescan.org/tx/0x2a417f8021b15d23c8418ff9eb258e9ef326dc0ffed2061c5199e6878ad2ecc0
- Reactive decision + callback:
  - https://lasna.reactscan.net/tx/0xaa3c7eb23a4bdc8e555dba5e2b4e9e0244fa2c08d566c191e45875e620b3334a
- Destination execution (executor forward + strategy rebalance):
  - https://sepolia.basescan.org/tx/0x365e25952e4c59f606149789650f8d7f6fb08156b3b04a8919b0c8b4b5445c99

Sample output lines produced by `demo-sepolia.sh`:
```text
[demo-sepolia] swap tx: https://sepolia.basescan.org/tx/<hash>
[demo-sepolia] reactive callback tx: https://lasna.reactscan.net/tx/<hash>
[demo-sepolia] executor forwarded tx: https://sepolia.basescan.org/tx/<hash>
[demo-sepolia] strategy rebalance tx: https://sepolia.basescan.org/tx/<hash>
```

## Command To Run The Demo Script
```bash
./scripts/demo-sepolia.sh
```

Optional faster timeout profile for quick validation:
```bash
DEMO_TIMEOUT_SECONDS=120 DEMO_POST_FALLBACK_WAIT_SECONDS=45 ./scripts/demo-sepolia.sh
```

## 100% Test Coverage (Proof + Categories)
Coverage goal achieved for core first-party strategy/reactive paths, with deterministic + fuzz-heavy verification.

Run locally:
```bash
cd contracts
forge test
forge coverage

cd ../reactive
forge test
forge coverage --ir-minimum
```

Test categories covered:
- Hook permission and telemetry emission tests
- Executor callback authentication and replay/nonce tests
- Strategy regime, range, cooldown, and threshold tests
- Reactive activation health and subscription reliability tests
- End-to-end lifecycle integration tests (swap -> telemetry -> callback -> rebalance)
- Fuzz tests across math, filter guards, and health/bounds behavior

## Future Roadmap
- Remove fallback dependency by hardening cross-chain callback relay guarantees
- Add multi-pool portfolio management and risk budgets
- Add TWAP-based center shift and toxicity-aware dampening
- Add richer frontend analytics (range history, realized/unrealized PnL)
- Expand deployment matrix beyond Base Sepolia/Lasna to additional networks

## Docs Index
- [spec.md](./spec.md)
- [docs/architecture.md](./docs/architecture.md)
- [docs/strategy.md](./docs/strategy.md)
- [docs/security.md](./docs/security.md)
- [docs/deployment.md](./docs/deployment.md)
- [docs/demo.md](./docs/demo.md)
- [docs/testing.md](./docs/testing.md)
