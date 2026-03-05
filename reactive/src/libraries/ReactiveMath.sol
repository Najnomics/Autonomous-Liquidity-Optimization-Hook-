// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";

library ReactiveMath {
    function absInt24(int24 value) internal pure returns (uint24) {
        int256 signed = int256(value);
        return uint24(uint256(signed < 0 ? -signed : signed));
    }

    function classify(uint256 metric, uint256 lowThreshold, uint256 highThreshold) internal pure returns (uint8) {
        if (metric <= lowThreshold) return 0;
        if (metric >= highThreshold) return 2;
        return 1;
    }

    function snapToSpacing(int24 tick, int24 tickSpacing) internal pure returns (int24) {
        int24 compressed = tick / tickSpacing;
        if (tick < 0 && tick % tickSpacing != 0) compressed--;
        return compressed * tickSpacing;
    }

    function toRange(int24 centerTick, int24 halfWidth, int24 tickSpacing) internal pure returns (int24 lower, int24 upper) {
        int24 center = snapToSpacing(centerTick, tickSpacing);
        lower = snapToSpacing(center - halfWidth, tickSpacing);
        upper = snapToSpacing(center + halfWidth, tickSpacing);

        int24 minTick = TickMath.minUsableTick(tickSpacing);
        int24 maxTick = TickMath.maxUsableTick(tickSpacing);
        if (lower < minTick) lower = minTick;
        if (upper > maxTick) upper = maxTick;

        if (lower >= upper) {
            lower = center - tickSpacing;
            upper = center + tickSpacing;
            if (lower < minTick) lower = minTick;
            if (upper > maxTick) upper = maxTick;
        }
    }
}
