// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {IPoolManager, SwapParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {CurrencyLibrary, Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {Constants} from "@uniswap/v4-core/test/utils/Constants.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {ImmutableState} from "@uniswap/v4-periphery/src/base/ImmutableState.sol";

import {EasyPosm} from "./utils/libraries/EasyPosm.sol";
import {BaseTest} from "./utils/BaseTest.sol";
import {LiquidityOptimizationHook} from "../src/LiquidityOptimizationHook.sol";

contract LiquidityOptimizationHookTest is BaseTest {
    using EasyPosm for IPositionManager;
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;
    using StateLibrary for IPoolManager;

    Currency internal currency0;
    Currency internal currency1;

    PoolKey internal poolKey;
    PoolId internal id;

    LiquidityOptimizationHook internal hook;

    function setUp() public {
        deployArtifactsAndLabel();
        (currency0, currency1) = deployCurrencyPair();

        address flags = address(uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG) ^ (0xABCD << 144));
        bytes memory constructorArgs = abi.encode(poolManager, address(this), uint16(3_000));
        deployCodeTo("LiquidityOptimizationHook.sol:LiquidityOptimizationHook", constructorArgs, flags);
        hook = LiquidityOptimizationHook(flags);

        poolKey = PoolKey(currency0, currency1, 3000, 60, IHooks(hook));
        id = poolKey.toId();

        hook.setTelemetryPool(poolKey, true);

        poolManager.initialize(poolKey, Constants.SQRT_PRICE_1_1);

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

    function testConstructorRevertsWhenAlphaAboveMax() public {
        address flags = address(uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG) ^ (0xAAAA << 144));
        bytes memory args = abi.encode(poolManager, address(this), uint16(10_001));

        vm.expectRevert(LiquidityOptimizationHook.InvalidAlpha.selector);
        deployCodeTo("LiquidityOptimizationHook.sol:LiquidityOptimizationHook", args, flags);
    }

    function testOnlyPoolManagerGate() public {
        SwapParams memory params = SwapParams({zeroForOne: true, amountSpecified: -1e18, sqrtPriceLimitX96: TickMath.MIN_SQRT_PRICE + 1});
        vm.expectRevert(ImmutableState.NotPoolManager.selector);
        hook.beforeSwap(address(this), poolKey, params, Constants.ZERO_BYTES);
    }

    function testSetTelemetryPoolById() public {
        bytes32 poolIdRaw = PoolId.unwrap(id);

        hook.setTelemetryPoolById(poolIdRaw, false);
        assertEq(hook.telemetryEnabled(id), false);

        hook.setTelemetryPoolById(poolIdRaw, true);
        assertEq(hook.telemetryEnabled(id), true);
    }

    function testEmitsTelemetryOnSwap() public {
        assertEq(hook.telemetryEnabled(id), true);

        uint256 amountIn = 2e18;
        swapRouter.swapExactTokensForTokens({
            amountIn: amountIn,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });

        (bool initialized, int24 lastTick, uint32 sampleCount,, uint256 lastVolumeProxy, uint256 ewmaAbsTickDelta, uint256 sequence) =
            hook.telemetry(id);

        assertTrue(initialized);
        assertEq(sampleCount, 1);
        assertEq(sequence, 1);
        assertGt(lastVolumeProxy, 0);
        assertEq(ewmaAbsTickDelta, 0);

        (, int24 currentTick,,) = poolManager.getSlot0(id);
        assertEq(lastTick, currentTick);
    }

    function testSkipsTelemetryWhenDisabled() public {
        hook.setTelemetryPool(poolKey, false);
        assertEq(hook.telemetryEnabled(id), false);

        swapRouter.swapExactTokensForTokens({
            amountIn: 2e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });

        (bool initialized,, uint32 sampleCount,,,,) = hook.telemetry(id);
        assertEq(initialized, false);
        assertEq(sampleCount, 0);
    }

    function testEwmaUpdatesAfterSecondSwap() public {
        swapRouter.swapExactTokensForTokens({
            amountIn: 3e18,
            amountOutMin: 0,
            zeroForOne: true,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });

        swapRouter.swapExactTokensForTokens({
            amountIn: 2e18,
            amountOutMin: 0,
            zeroForOne: false,
            poolKey: poolKey,
            hookData: Constants.ZERO_BYTES,
            receiver: address(this),
            deadline: block.timestamp + 1
        });

        (bool initialized,, uint32 sampleCount,, uint256 lastVolumeProxy, uint256 ewmaAbsTickDelta, uint256 sequence) =
            hook.telemetry(id);

        assertTrue(initialized);
        assertEq(sampleCount, 2);
        assertEq(sequence, 2);
        assertGt(lastVolumeProxy, 0);
        assertGt(ewmaAbsTickDelta, 0);
    }

    function testFuzzSetTelemetryById(bool enabled) public {
        hook.setTelemetryPoolById(PoolId.unwrap(id), enabled);
        assertEq(hook.telemetryEnabled(id), enabled);
    }
}
