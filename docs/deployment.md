# Deployment

## Live Deployment Registry (2026-02-25)

### Base Sepolia (chainId `84532`)

#### Deployed contracts

| Component | Address | Deployment tx |
| --- | --- | --- |
| LiquidityOptimizationHook | [`0xB2508741131eFedF376f0FB0b7050AE8c6B800C0`](https://sepolia.basescan.org/address/0xB2508741131eFedF376f0FB0b7050AE8c6B800C0) | [`0xa6b70f1f7d9940a18dab862b4f2462b2b4c609630d2309f0dca0ce2d342430de`](https://sepolia.basescan.org/tx/0xa6b70f1f7d9940a18dab862b4f2462b2b4c609630d2309f0dca0ce2d342430de) |
| StrategyManager | [`0x79cBeC5f3f54d24d105F13B95E417fc97c8CB775`](https://sepolia.basescan.org/address/0x79cBeC5f3f54d24d105F13B95E417fc97c8CB775) | [`0xf151e87d5c713de551b1d3c9730dc71ac64e88106549882d9aa17c5ecaf1ed00`](https://sepolia.basescan.org/tx/0xf151e87d5c713de551b1d3c9730dc71ac64e88106549882d9aa17c5ecaf1ed00) |
| RebalanceExecutor | [`0xF03d524E94aBff7923E0d2139A453Bc2afaE3e57`](https://sepolia.basescan.org/address/0xF03d524E94aBff7923E0d2139A453Bc2afaE3e57) | [`0xc6539e46edd005b550a8cafa4d75ca84f7c45db35c0a4e47807e01f82beb23c2`](https://sepolia.basescan.org/tx/0xc6539e46edd005b550a8cafa4d75ca84f7c45db35c0a4e47807e01f82beb23c2) |

#### Post-deploy configuration transactions

| Action | Tx |
| --- | --- |
| `StrategyManager.setExecutor(executor)` | [`0xc7caf40ec8287f6f0720d8229e9e66b2139ffc5174f4b4bf7b35d2f1603f7cd9`](https://sepolia.basescan.org/tx/0xc7caf40ec8287f6f0720d8229e9e66b2139ffc5174f4b4bf7b35d2f1603f7cd9) |
| `LiquidityOptimizationHook.setTelemetryPool(poolKey, true)` | [`0x995d82d0b799784407bd70ace606c4931f24a21f660ea43b17dfc99a89ba0740`](https://sepolia.basescan.org/tx/0x995d82d0b799784407bd70ace606c4931f24a21f660ea43b17dfc99a89ba0740) |

#### Deployment inputs

| Item | Value |
| --- | --- |
| Deployer / Owner | [`0x4b992F2Fbf714C0fCBb23baC5130Ace48CaD00cd`](https://sepolia.basescan.org/address/0x4b992F2Fbf714C0fCBb23baC5130Ace48CaD00cd) |
| Pool manager | [`0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408`](https://sepolia.basescan.org/address/0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408) |
| Position manager | [`0x4b2Fd7052d009D66E87391a154e11f4A9fFB75D2`](https://sepolia.basescan.org/address/0x4b2Fd7052d009D66E87391a154e11f4A9fFB75D2) |
| Permit2 | [`0x000000000022D473030F116dDEE9F6B43aC78BA3`](https://sepolia.basescan.org/address/0x000000000022D473030F116dDEE9F6B43aC78BA3) |
| Token0 (USDC) | [`0x036CbD53842c5426634e7929541eC2318f3dCf7e`](https://sepolia.basescan.org/address/0x036CbD53842c5426634e7929541eC2318f3dCf7e) |
| Token1 (WETH) | [`0x4200000000000000000000000000000000000006`](https://sepolia.basescan.org/address/0x4200000000000000000000000000000000000006) |
| Destination callback proxy | [`0xa6eA49Ed671B8a4dfCDd34E36b7a75Ac79B8A5a6`](https://sepolia.basescan.org/address/0xa6eA49Ed671B8a4dfCDd34E36b7a75Ac79B8A5a6) |
| PoolId | `0x24a9d49fee23a732626af9c62262fef71d13f061a27b8b2d053c6e29f9a136c1` |

### Reactive Lasna (chainId `5318007`)

| Component | Address | Deployment tx |
| --- | --- | --- |
| LiquidityOptimizationReactive | [`0x9E76ac4D0D660248724cc7626B168A1D677fB0A8`](https://lasna.reactscan.net/address/0x9E76ac4D0D660248724cc7626B168A1D677fB0A8) | [`0x5cc88243bc9ad3cf0916a37edffe6bbcfe010922862c70d5b2c760d3a1c74118`](https://lasna.reactscan.net/tx/0x5cc88243bc9ad3cf0916a37edffe6bbcfe010922862c70d5b2c760d3a1c74118) |
| System contract / callback proxy | [`0x0000000000000000000000000000000000fffFfF`](https://lasna.reactscan.net/address/0x0000000000000000000000000000000000fffFfF) | n/a (network predeploy) |

## Deployment Artifacts

- Base Sepolia broadcast file: `contracts/broadcast/Deploy.s.sol/84532/run-latest.json`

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
