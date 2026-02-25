// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {StrategyMath} from "../src/libraries/StrategyMath.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

contract StrategyMathTest is Test {
    function testAbsHelpers() public {
        assertEq(StrategyMath.absInt24(-7), 7);
        assertEq(StrategyMath.absInt24(7), 7);

        assertEq(StrategyMath.absInt128(-11), 11);
        assertEq(StrategyMath.absInt128(11), 11);
    }

    function testEwma() public {
        assertEq(StrategyMath.ewma(0, 100, 3_000), 100);
        assertEq(StrategyMath.ewma(100, 200, 0), 100);
        assertEq(StrategyMath.ewma(100, 200, 10_000), 200);
        assertEq(StrategyMath.ewma(100, 200, 5_000), 150);
    }

    function testClassifyRegime() public {
        assertEq(StrategyMath.classify(10, 20, 100), 0);
        assertEq(StrategyMath.classify(50, 20, 100), 1);
        assertEq(StrategyMath.classify(150, 20, 100), 2);
    }

    function testBoundedRangeAlignedToTickSpacing() public {
        (int24 lower, int24 upper) = StrategyMath.boundedRange(137, 180, 60);
        assertEq(lower % 60, 0);
        assertEq(upper % 60, 0);
        assertLt(lower, upper);
    }

    function testFuzzClassify(uint256 metric, uint32 lowRaw, uint32 highRaw) public {
        uint256 low = lowRaw;
        uint256 high = highRaw;

        if (low > high) {
            (low, high) = (high, low);
        }

        uint8 regime = StrategyMath.classify(metric, low, high);
        assertLe(regime, 2);

        if (metric <= low) assertEq(regime, 0);
        else if (metric >= high) assertEq(regime, 2);
        else assertEq(regime, 1);
    }

    function testFuzzSnapToSpacing(int24 tickRaw, uint8 spacingRaw) public {
        int24 spacing = int24(int256(uint256(spacingRaw) + 1));
        int24 tick = int24(bound(tickRaw, -887200, 887200));

        int24 snapped = StrategyMath.snapToSpacing(tick, spacing);
        assertEq(snapped % spacing, 0);
    }

    function testFuzzBoundedRange(int24 centerRaw, int24 halfWidthRaw) public {
        int24 center = int24(bound(centerRaw, -887200, 887200));
        int24 halfWidth = int24(bound(halfWidthRaw, 1, 10_000));

        (int24 lower, int24 upper) = StrategyMath.boundedRange(center, halfWidth, 60);

        assertLt(lower, upper);
        assertEq(lower % 60, 0);
        assertEq(upper % 60, 0);
    }

    function testBoundedRangeClampsLowerEdge() public {
        int24 spacing = 60;
        int24 minTick = TickMath.minUsableTick(spacing);

        (int24 lower, int24 upper) = StrategyMath.boundedRange(minTick, 1200, spacing);
        assertEq(lower, minTick);
        assertGt(upper, lower);
    }

    function testBoundedRangeClampsUpperEdge() public {
        int24 spacing = 60;
        int24 maxTick = TickMath.maxUsableTick(spacing);

        (int24 lower, int24 upper) = StrategyMath.boundedRange(maxTick, 1200, spacing);
        assertEq(upper, maxTick);
        assertLt(lower, upper);
    }

    function testBoundedRangeFallbackWhenCollapsed() public {
        int24 spacing = 60;
        int24 minTick = TickMath.minUsableTick(spacing);

        (int24 lower, int24 upper) = StrategyMath.boundedRange(minTick, 0, spacing);
        assertEq(lower, minTick);
        assertEq(upper, minTick + spacing);
    }

    function testBoundedRangeFallbackUpperClamp() public {
        int24 spacing = 60;
        int24 maxTick = TickMath.maxUsableTick(spacing);

        (int24 lower, int24 upper) = StrategyMath.boundedRange(maxTick, 0, spacing);
        assertEq(upper, maxTick);
        assertEq(lower, maxTick - spacing);
    }
}
