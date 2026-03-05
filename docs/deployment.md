# Deployment

## Live Deployment Registry (2026-03-03)

### Base Sepolia (chainId `84532`)

#### Deployed contracts

| Component | Address | Deployment tx |
| --- | --- | --- |
| LiquidityOptimizationHook | [`0xB2508741131eFedF376f0FB0b7050AE8c6B800C0`](https://sepolia.basescan.org/address/0xB2508741131eFedF376f0FB0b7050AE8c6B800C0) | [`0xa6b70f1f7d9940a18dab862b4f2462b2b4c609630d2309f0dca0ce2d342430de`](https://sepolia.basescan.org/tx/0xa6b70f1f7d9940a18dab862b4f2462b2b4c609630d2309f0dca0ce2d342430de) |
| DemoToken (rUSD) | [`0x32a0D5471A08C605e53F7a8adDFA5f59d3654e15`](https://sepolia.basescan.org/address/0x32a0D5471A08C605e53F7a8adDFA5f59d3654e15) | [`0x6fcbc8c0d4aff877f2194ead3a1527a6b3e627cf5a65625de20eeb461f3e3bc2`](https://sepolia.basescan.org/tx/0x6fcbc8c0d4aff877f2194ead3a1527a6b3e627cf5a65625de20eeb461f3e3bc2) |
| StrategyManager | [`0xD2a9b94a4a6d322e5DFC26Dd07318a4be4f91438`](https://sepolia.basescan.org/address/0xD2a9b94a4a6d322e5DFC26Dd07318a4be4f91438) | [`0xc42914a5664ec242c01814bd3bd166bbb33da4db060cf163b752a1c89a602265`](https://sepolia.basescan.org/tx/0xc42914a5664ec242c01814bd3bd166bbb33da4db060cf163b752a1c89a602265) |
| RebalanceExecutor | [`0xCf817e6Abe22f1693FB2FC488Fc6774A51d1F67c`](https://sepolia.basescan.org/address/0xCf817e6Abe22f1693FB2FC488Fc6774A51d1F67c) | [`0x800837cfa389876682b8fba407ea6a40f1b393875840c95bb2e46250b270d199`](https://sepolia.basescan.org/tx/0x800837cfa389876682b8fba407ea6a40f1b393875840c95bb2e46250b270d199) |

#### Post-deploy configuration transactions

| Action | Tx |
| --- | --- |
| `StrategyManager.setExecutor(executor)` | [`0x2e24aca9384c5b3b3ef848e4a9f1ad568836c93d099f497a1c9bf4f735216d41`](https://sepolia.basescan.org/tx/0x2e24aca9384c5b3b3ef848e4a9f1ad568836c93d099f497a1c9bf4f735216d41) |
| `LiquidityOptimizationHook.setTelemetryPool(poolKey, true)` | [`0xd2f45185bf56719cc1d4bf68498f093c5fd19cc8c6dec718380571a3499d06ec`](https://sepolia.basescan.org/tx/0xd2f45185bf56719cc1d4bf68498f093c5fd19cc8c6dec718380571a3499d06ec) |

#### Deployment inputs

| Item | Value |
| --- | --- |
| Deployer / Owner | [`0x4b992F2Fbf714C0fCBb23baC5130Ace48CaD00cd`](https://sepolia.basescan.org/address/0x4b992F2Fbf714C0fCBb23baC5130Ace48CaD00cd) |
| Pool manager | [`0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408`](https://sepolia.basescan.org/address/0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408) |
| Position manager | [`0x4B2C77d209D3405F41a037Ec6c77F7F5b8e2ca80`](https://sepolia.basescan.org/address/0x4B2C77d209D3405F41a037Ec6c77F7F5b8e2ca80) |
| Permit2 | [`0x000000000022D473030F116dDEE9F6B43aC78BA3`](https://sepolia.basescan.org/address/0x000000000022D473030F116dDEE9F6B43aC78BA3) |
| Token0 (rUSD demo token) | [`0x32a0D5471A08C605e53F7a8adDFA5f59d3654e15`](https://sepolia.basescan.org/address/0x32a0D5471A08C605e53F7a8adDFA5f59d3654e15) |
| Token1 (WETH) | [`0x4200000000000000000000000000000000000006`](https://sepolia.basescan.org/address/0x4200000000000000000000000000000000000006) |
| Destination callback proxy | [`0xa6eA49Ed671B8a4dfCDd34E36b7a75Ac79B8A5a6`](https://sepolia.basescan.org/address/0xa6eA49Ed671B8a4dfCDd34E36b7a75Ac79B8A5a6) |
| PoolId | `0x3e76fe00e0c4da4d0da04fccd9bb958e24d3b3781125a05cfeefd0cf6109378f` |

### Reactive Lasna (chainId `5318007`)

| Component | Address | Deployment tx |
| --- | --- | --- |
| LiquidityOptimizationReactive | [`0x153adecBa2E533819c0E2D4849F786243d32930E`](https://lasna.reactscan.net/address/0x153adecBa2E533819c0E2D4849F786243d32930E) | [`0x84372c49c5da214cf1da9d995de9603c09a6c9ae152815887b5acb076ef5af2a`](https://lasna.reactscan.net/tx/0x84372c49c5da214cf1da9d995de9603c09a6c9ae152815887b5acb076ef5af2a) |
| System contract / callback proxy | [`0x0000000000000000000000000000000000fffFfF`](https://lasna.reactscan.net/address/0x0000000000000000000000000000000000fffFfF) | n/a (network predeploy) |

Reactive subscription activation tx: [`0x81833b03fd8444b4077d27a5c037423b13dcbf907a2d80b1311a7ed9ed1ac5a6`](https://lasna.reactscan.net/tx/0x81833b03fd8444b4077d27a5c037423b13dcbf907a2d80b1311a7ed9ed1ac5a6)

## Deployment Artifacts

- Base Sepolia broadcast files:
  - `contracts/broadcast/Deploy.s.sol/84532/run-latest.json`
  - `contracts/broadcast/DeployStrategyExecutor.s.sol/84532/run-latest.json`

## Latest Demo Transactions (2026-03-04)

| Stage | Tx |
| --- | --- |
| Bootstrap `initializePool` | [`0x972cf37b06c9a31dc755d0dae8d0a00eb11085442f4522c14036a0bd74b569d5`](https://sepolia.basescan.org/tx/0x972cf37b06c9a31dc755d0dae8d0a00eb11085442f4522c14036a0bd74b569d5) |
| Bootstrap `token0 approve` | [`0x65b13d34c0671444bd666cb2c77f9344cdb1702fcc2d2b6ccbc04c9344ebd99e`](https://sepolia.basescan.org/tx/0x65b13d34c0671444bd666cb2c77f9344cdb1702fcc2d2b6ccbc04c9344ebd99e) |
| Bootstrap `token1 approve` | [`0x058182a576e96b086291bb210b519520dcca4b24196d2bba7ae8545adc24cf43`](https://sepolia.basescan.org/tx/0x058182a576e96b086291bb210b519520dcca4b24196d2bba7ae8545adc24cf43) |
| Bootstrap `strategy deposit` | [`0x4040a5df9303d42a4b1f37ea6bd9a99253b8676c12704c5be988c5d53145cf15`](https://sepolia.basescan.org/tx/0x4040a5df9303d42a4b1f37ea6bd9a99253b8676c12704c5be988c5d53145cf15) |
| Bootstrap `initializePosition` | [`0xaa474f8a609696b9aa8f37d407ef00b9722f223d48669cf6ecced14411fd8db7`](https://sepolia.basescan.org/tx/0xaa474f8a609696b9aa8f37d407ef00b9722f223d48669cf6ecced14411fd8db7) |
| Bootstrap `setConfig` (fast demo thresholds) | [`0xf85b797d9c6104cadf26bdf20b6b75d8b5951119532d0e6010ed302ca8fdac61`](https://sepolia.basescan.org/tx/0xf85b797d9c6104cadf26bdf20b6b75d8b5951119532d0e6010ed302ca8fdac61) |
| Demo `reactVM allowlist` | [`0xb585bd1249b975e5d345c8d822cbf181b60bc5076b6f55d9623319d123a4700d`](https://sepolia.basescan.org/tx/0xb585bd1249b975e5d345c8d822cbf181b60bc5076b6f55d9623319d123a4700d) |
| Demo `callback reserve topup` | [`0xe8eebb846e77b033158aa52bb608553705a5c5933bb3ed52ad540c0f55b7aa33`](https://sepolia.basescan.org/tx/0xe8eebb846e77b033158aa52bb608553705a5c5933bb3ed52ad540c0f55b7aa33) |
| Demo `swap approve` | [`0x4114b2e9aa045a709c4246afb1265c7ae2215428b6c1efb3566212972673ed42`](https://sepolia.basescan.org/tx/0x4114b2e9aa045a709c4246afb1265c7ae2215428b6c1efb3566212972673ed42) |
| Demo `swap` (hook telemetry emitted) | [`0x2a417f8021b15d23c8418ff9eb258e9ef326dc0ffed2061c5199e6878ad2ecc0`](https://sepolia.basescan.org/tx/0x2a417f8021b15d23c8418ff9eb258e9ef326dc0ffed2061c5199e6878ad2ecc0) |
| Demo `reactive decision + callback event` | [`0xaa3c7eb23a4bdc8e555dba5e2b4e9e0244fa2c08d566c191e45875e620b3334a`](https://lasna.reactscan.net/tx/0xaa3c7eb23a4bdc8e555dba5e2b4e9e0244fa2c08d566c191e45875e620b3334a) |
| Demo `fallback recovered nonce-1 reactive plan` | [`0xc5b190c00d21ce086b5d52380e6c6cd81b565d022ff017752e0e86b750579fe5`](https://lasna.reactscan.net/tx/0xc5b190c00d21ce086b5d52380e6c6cd81b565d022ff017752e0e86b750579fe5) |
| Demo `executor forward + strategy rebalance` | [`0x365e25952e4c59f606149789650f8d7f6fb08156b3b04a8919b0c8b4b5445c99`](https://sepolia.basescan.org/tx/0x365e25952e4c59f606149789650f8d7f6fb08156b3b04a8919b0c8b4b5445c99) |

Reactive relay status: `RebalancePlanned` + destination callback execution confirmed.

## Dependency bootstrap
```bash
./scripts/bootstrap.sh
./scripts/verify-deps.sh
```

`bootstrap.sh` enforces shared dependencies by pinning root submodules and linking:
- `contracts/lib -> ../lib`
- `reactive/lib -> ../lib`

## Local (Anvil)
```bash
make deploy-local
make demo-local
```

## Sepolia
```bash
make deploy-sepolia
make demo-sepolia
```

## Reactive / RVM
```bash
make deploy-reactive
```

## Environment files
- `contracts/.env.example`
- `reactive/.env.example`
- `frontend/.env.example`
