// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";

import {LiquidityOptimizationHook} from "../src/LiquidityOptimizationHook.sol";
import {StrategyManager} from "../src/StrategyManager.sol";
import {RebalanceExecutor} from "../src/RebalanceExecutor.sol";
import {IStrategyManager} from "../src/interfaces/IStrategyManager.sol";

contract Deploy is Script {
    address internal constant CREATE2_DEPLOYER = 0x4e59b44847b379578588920cA78FbF26c0B4956C;

    struct DeployContext {
        uint256 privateKey;
        address deployer;
        IPoolManager poolManager;
        IPositionManager positionManager;
        IPermit2 permit2;
        address callbackProxy;
        address currencyA;
        address currencyB;
        uint24 fee;
        int24 tickSpacing;
        uint16 ewmaAlphaBps;
    }

    function run()
        external
        returns (
            LiquidityOptimizationHook hook,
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
        ctx.currencyA = vm.envAddress("TOKEN0");
        ctx.currencyB = vm.envAddress("TOKEN1");
        ctx.fee = uint24(vm.envOr("POOL_FEE", uint256(3000)));
        ctx.tickSpacing = int24(int256(vm.envOr("POOL_TICK_SPACING", uint256(60))));
        ctx.ewmaAlphaBps = uint16(vm.envOr("EWMA_ALPHA_BPS", uint256(3000)));

        (Currency currency0, Currency currency1) = ctx.currencyA < ctx.currencyB
            ? (Currency.wrap(ctx.currencyA), Currency.wrap(ctx.currencyB))
            : (Currency.wrap(ctx.currencyB), Currency.wrap(ctx.currencyA));

        uint160 flags = uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG);

        bytes memory hookConstructorArgs = abi.encode(ctx.poolManager, ctx.deployer, ctx.ewmaAlphaBps);
        (address minedHookAddress, bytes32 salt) =
            HookMiner.find(CREATE2_DEPLOYER, flags, type(LiquidityOptimizationHook).creationCode, hookConstructorArgs);

        vm.startBroadcast(ctx.privateKey);

        hook = new LiquidityOptimizationHook{salt: salt}(ctx.poolManager, ctx.deployer, ctx.ewmaAlphaBps);
        require(address(hook) == minedHookAddress, "hook address mismatch");

        poolKey = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: ctx.fee,
            tickSpacing: ctx.tickSpacing,
            hooks: IHooks(hook)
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

        strategy = new StrategyManager(ctx.poolManager, ctx.positionManager, ctx.permit2, poolKey, cfg, ctx.deployer);
        executor = new RebalanceExecutor(IStrategyManager(address(strategy)), ctx.callbackProxy, ctx.deployer);

        strategy.setExecutor(address(executor));
        hook.setTelemetryPool(poolKey, true);

        vm.stopBroadcast();
    }
}
