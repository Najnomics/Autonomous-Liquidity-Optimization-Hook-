// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";

import {LiquidityOptimizationHook} from "../src/LiquidityOptimizationHook.sol";
import {StrategyManager} from "../src/StrategyManager.sol";
import {RebalanceExecutor} from "../src/RebalanceExecutor.sol";
import {IStrategyManager} from "../src/interfaces/IStrategyManager.sol";

contract DeployStrategyExecutor is Script {
    struct DeployContext {
        uint256 privateKey;
        address deployer;
        IPoolManager poolManager;
        IPositionManager positionManager;
        IPermit2 permit2;
        address callbackProxy;
        address hookAddress;
        address currencyA;
        address currencyB;
        uint24 fee;
        int24 tickSpacing;
    }

    function run()
        external
        returns (
            StrategyManager strategy,
            RebalanceExecutor executor,
            PoolKey memory poolKey
        )
    {
        DeployContext memory ctx;
        ctx.privateKey = vm.envUint("PRIVATE_KEY");
        ctx.deployer = vm.addr(ctx.privateKey);
        ctx.poolManager = IPoolManager(vm.envAddress("POOL_MANAGER"));
        ctx.positionManager = IPositionManager(vm.envAddress("POSITION_MANAGER"));
        ctx.permit2 = IPermit2(vm.envAddress("PERMIT2"));
        ctx.callbackProxy = vm.envAddress("CALLBACK_PROXY");
        ctx.hookAddress = vm.envAddress("HOOK_ADDRESS");
        ctx.currencyA = vm.envAddress("TOKEN0");
        ctx.currencyB = vm.envAddress("TOKEN1");
        ctx.fee = uint24(vm.envOr("POOL_FEE", uint256(3000)));
        ctx.tickSpacing = int24(int256(vm.envOr("POOL_TICK_SPACING", uint256(60))));

        (Currency currency0, Currency currency1) = ctx.currencyA < ctx.currencyB
            ? (Currency.wrap(ctx.currencyA), Currency.wrap(ctx.currencyB))
            : (Currency.wrap(ctx.currencyB), Currency.wrap(ctx.currencyA));

        poolKey = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: ctx.fee,
            tickSpacing: ctx.tickSpacing,
            hooks: IHooks(ctx.hookAddress)
        });

        StrategyManager.StrategyConfig memory cfg = StrategyManager.StrategyConfig({
            poolId: bytes32(0),
            baseRangeWidth: int24(int256(vm.envOr("BASE_RANGE_WIDTH", uint256(300)))),
            lowVolWidth: int24(int256(vm.envOr("LOW_VOL_WIDTH", uint256(180)))),
            highVolWidth: int24(int256(vm.envOr("HIGH_VOL_WIDTH", uint256(900)))),
            tickMoveThreshold: int24(int256(vm.envOr("TICK_MOVE_THRESHOLD", uint256(60)))),
            cooldownSeconds: uint32(vm.envOr("COOLDOWN_SECONDS", uint256(300))),
            maxRebalanceGas: uint64(vm.envOr("MAX_REBALANCE_GAS", uint256(1_200_000))),
            lowVolThreshold: uint24(vm.envOr("LOW_VOL_THRESHOLD", uint256(10))),
            highVolThreshold: uint24(vm.envOr("HIGH_VOL_THRESHOLD", uint256(40)))
        });

        vm.startBroadcast(ctx.privateKey);

        strategy = new StrategyManager(ctx.poolManager, ctx.positionManager, ctx.permit2, poolKey, cfg, ctx.deployer);
        executor = new RebalanceExecutor(IStrategyManager(address(strategy)), ctx.callbackProxy, ctx.deployer);

        strategy.setExecutor(address(executor));
        LiquidityOptimizationHook(ctx.hookAddress).setTelemetryPool(poolKey, true);

        vm.stopBroadcast();
    }
}
