# Autonomous Liquidity Optimization Hook

<p align="left">
  <img src="./assets/uniswap-v4-mark.svg" alt="Uniswap v4" width="28" />
  <img src="./assets/reactive-mark.svg" alt="Reactive" width="28" />
</p>

Deterministic autonomous LP management for Uniswap v4 using Reactive callbacks.

## Problem
Institutional LP strategies usually depend on offchain bots/keepers. That introduces liveness, trust, and operational risk.

## Solution
This monorepo implements an Origin -> Reactive -> Destination architecture:
- Origin hook emits telemetry on swap activity.
- Reactive contract subscribes to telemetry, computes deterministic volatility regime, and emits callback payloads.
- Destination executor authenticates callback source and applies rebalance through strategy manager.

No offchain keeper is required for strategy decisioning.

## Repository Layout
```text
/
  context/
  assets/
  docs/
  scripts/
  contracts/
  reactive/
  frontend/
  shared/
  spec.md
  README.md
  SECURITY.md
  CONTRIBUTING.md
  .github/workflows/ci.yml
```

## Quick Start
### 1) Bootstrap pinned dependencies
```bash
./scripts/bootstrap.sh
./scripts/verify-deps.sh
```

### 2) Contracts
```bash
cd contracts
forge build
forge test
forge coverage
```

### 3) Reactive contract package
```bash
cd reactive
forge build
forge test
```

### 4) Frontend
```bash
cd frontend
pnpm install
pnpm build
```

### 5) Demo targets
```bash
make demo-local
make demo-sepolia
```

## Required Dependency Pins
Pinned and verified:
- `lib/v4-periphery`: `3779387e5d296f39df543d23524b050f89a62917`
- `lib/v4-core`: `59d3ecf53afa9264a16bba0e38f4c5d2231f80bc`
- `contracts/lib` and `reactive/lib` are symlinked to root `lib/` so all Foundry packages resolve identical commits.

## Integrations
- Uniswap v4 hooks and periphery/core primitives
- Reactive subscription + callback event transport model

## Live Deployments
- Base Sepolia:
  - Hook: `0xB2508741131eFedF376f0FB0b7050AE8c6B800C0`
  - StrategyManager: `0x79cBeC5f3f54d24d105F13B95E417fc97c8CB775`
  - RebalanceExecutor: `0xF03d524E94aBff7923E0d2139A453Bc2afaE3e57`
- Reactive Lasna:
  - LiquidityOptimizationReactive: `0x9E76ac4D0D660248724cc7626B168A1D677fB0A8`
- Full registry and tx links: [`docs/deployment.md`](./docs/deployment.md)

## Documentation Index
- [Architecture Spec](./spec.md)
- [Overview](./docs/overview.md)
- [Architecture](./docs/architecture.md)
- [Strategy](./docs/strategy.md)
- [Security](./docs/security.md)
- [Deployment](./docs/deployment.md)
- [Demo](./docs/demo.md)
- [API](./docs/api.md)
- [Testing](./docs/testing.md)
- [Frontend](./docs/frontend.md)

## Assumptions / TBD
- `context/uniswap_docs` is used as local Uniswap v4 docs source.
- Callback proxy addresses are configured per environment.
- This iteration targets deterministic baseline strategy and demoability first.
