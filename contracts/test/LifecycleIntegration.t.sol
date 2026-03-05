// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency, CurrencyLibrary} from "@uniswap/v4-core/src/types/Currency.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {EasyPosm} from "./utils/libraries/EasyPosm.sol";
import {BaseTest} from "./utils/BaseTest.sol";

import {LiquidityOptimizationHook} from "../src/LiquidityOptimizationHook.sol";
import {StrategyManager} from "../src/StrategyManager.sol";
import {RebalanceExecutor} from "../src/RebalanceExecutor.sol";
import {IStrategyManager} from "../src/interfaces/IStrategyManager.sol";

contract LifecycleIntegrationTest is BaseTest {
    using EasyPosm for IPositionManager;
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;
    using StateLibrary for IPoolManager;

    Currency internal currency0;
    Currency internal currency1;

    PoolKey internal poolKey;
    PoolId internal pool;

    LiquidityOptimizationHook internal hook;
    StrategyManager internal strategy;
    RebalanceExecutor internal executor;

    address internal callbackProxy = address(0xCA11BACC);
    address internal reactVM = address(0xBEEFCAFE);

    function setUp() public {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();

        address flags = address(uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG) ^ (0xDCBA << 144));
        bytes memory constructorArgs = abi.encode(poolManager, address(this), uint16(3_000));
        deployCodeTo("LiquidityOptimizationHook.sol:LiquidityOptimizationHook", constructorArgs, flags);
        hook = LiquidityOptimizationHook(flags);

        poolKey = PoolKey(currency0, currency1, 3000, 60, IHooks(hook));
        pool = poolKey.toId();

        hook.setTelemetryPool(poolKey, true);

        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

        _seedPassiveLiquidity();

        StrategyManager.StrategyConfig memory cfg = StrategyManager.StrategyConfig({
            poolId: bytes32(0),
            baseRangeWidth: 300,
            lowVolWidth: 180,
            highVolWidth: 900,
            tickMoveThreshold: 1,
            cooldownSeconds: 1,
            maxRebalanceGas: 1_000_000,
            lowVolThreshold: 8,
            highVolThreshold: 40
        });

        strategy = new StrategyManager(poolManager, positionManager, permit2, poolKey, cfg, address(this));
        executor = new RebalanceExecutor(IStrategyManager(address(strategy)), callbackProxy, address(this));

        strategy.setExecutor(address(executor));
        executor.setReactVMAllowed(reactVM, true);

        MockERC20 t0 = MockERC20(Currency.unwrap(currency0));
        MockERC20 t1 = MockERC20(Currency.unwrap(currency1));

        t0.approve(address(strategy), type(uint256).max);
        t1.approve(address(strategy), type(uint256).max);

        strategy.deposit(1_000e18, 1_000e18, address(this));
        strategy.initializePosition(-600, 600, 80e18, 800e18, 800e18);
    }

    function testEndToEndRangesMoveViaCallbackSimulation() public {
        (uint256 oldTokenId, int24 oldLower, int24 oldUpper,) = strategy.positionState();
        assertTrue(oldTokenId > 0);

        swapRouter.swapExactTokensForTokens({
            amountIn: 4e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });

        (,, uint32 samples,, uint256 rollingAbsTickDelta,,) = hook.telemetry(pool);
        assertEq(samples, 1);

        (, int24 currentTick,,) = poolManager.getSlot0(pool);
        strategy.syncTelemetryWindow(currentTick, rollingAbsTickDelta);

        vm.warp(block.timestamp + 2);

        (int24 nextLower, int24 nextUpper,) = strategy.previewRange(currentTick, rollingAbsTickDelta);
        bytes32 strategyPoolId = strategy.poolId();

        vm.prank(callbackProxy);
        executor.rebalance(reactVM, strategyPoolId, nextLower, nextUpper, 0, bytes(""));

        (uint256 newTokenId, int24 newLower, int24 newUpper,) = strategy.positionState();

        assertTrue(newTokenId > 0);
        assertTrue(newTokenId != oldTokenId);
        assertEq(newLower, nextLower);
        assertEq(newUpper, nextUpper);
        assertEq(strategy.expectedNonce(), 1);

        vm.prank(callbackProxy);
        executor.rebalance(reactVM, strategyPoolId, nextLower, nextUpper, 0, bytes(""));
        assertEq(strategy.expectedNonce(), 1);
    }

    function _seedPassiveLiquidity() internal {
        int24 tickLower = TickMath.minUsableTick(poolKey.tickSpacing);
        int24 tickUpper = TickMath.maxUsableTick(poolKey.tickSpacing);

        uint128 liquidityAmount = 120e18;

        (uint256 amount0Expected, uint256 amount1Expected) = LiquidityAmounts.getAmountsForLiquidity(
            Constants.SQRT_PRICE_1_1,
            TickMath.getSqrtPriceAtTick(tickLower),
            TickMath.getSqrtPriceAtTick(tickUpper),
            liquidityAmount
        );

        positionManager.mint(
            poolKey,
            tickLower,
            tickUpper,
            liquidityAmount,
            amount0Expected + 1,
            amount1Expected + 1,
            address(this),
            block.timestamp,
            Constants.ZERO_BYTES
        );
    }
}
