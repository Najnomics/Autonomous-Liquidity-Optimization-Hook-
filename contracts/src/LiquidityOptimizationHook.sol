// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseHook} from "@uniswap/v4-periphery/src/utils/BaseHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager, SwapParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BalanceDeltaLibrary} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

import {StrategyMath} from "./libraries/StrategyMath.sol";

/// @notice Minimal Uniswap v4 hook that emits deterministic telemetry for reactive strategy execution.
contract LiquidityOptimizationHook is BaseHook, Ownable {
    using PoolIdLibrary for PoolKey;
    using BalanceDeltaLibrary for BalanceDelta;

    error InvalidAlpha();

    struct PoolTelemetryState {
        bool initialized;
        int24 lastTick;
        uint32 sampleCount;
        uint64 lastTimestamp;
        uint256 lastVolumeProxy;
        uint256 ewmaAbsTickDelta;
        uint256 sequence;
    }

    uint16 public immutable ewmaAlphaBps;

    mapping(PoolId => bool) public telemetryEnabled;
    mapping(PoolId => PoolTelemetryState) public telemetry;

    event TelemetryPoolUpdated(bytes32 indexed poolId, bool enabled);
    event TelemetryEmitted(
        bytes32 indexed poolId,
        int24 tick,
        int24 tickDelta,
        uint128 liquidity,
        uint24 lpFee,
        uint256 volumeProxy,
        uint256 ewmaAbsTickDelta,
        uint256 timestamp,
        uint256 sequence
    );

    constructor(IPoolManager _poolManager, address initialOwner, uint16 _ewmaAlphaBps)
        BaseHook(_poolManager)
        Ownable(initialOwner)
    {
        if (_ewmaAlphaBps > 10_000) revert InvalidAlpha();
        ewmaAlphaBps = _ewmaAlphaBps;
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    function setTelemetryPool(PoolKey calldata key, bool enabled) external onlyOwner {
        PoolId id = key.toId();
        telemetryEnabled[id] = enabled;
        emit TelemetryPoolUpdated(PoolId.unwrap(id), enabled);
    }

    function setTelemetryPoolById(bytes32 poolIdRaw, bool enabled) external onlyOwner {
        telemetryEnabled[PoolId.wrap(poolIdRaw)] = enabled;
        emit TelemetryPoolUpdated(poolIdRaw, enabled);
    }

    function _beforeSwap(address, PoolKey calldata, SwapParams calldata, bytes calldata)
        internal
        pure
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function _afterSwap(address, PoolKey calldata key, SwapParams calldata, BalanceDelta delta, bytes calldata)
        internal
        override
        returns (bytes4, int128)
    {
        PoolId id = key.toId();
        if (!telemetryEnabled[id]) {
            return (BaseHook.afterSwap.selector, 0);
        }

        (, int24 currentTick,, uint24 lpFee) = StateLibrary.getSlot0(poolManager, id);
        uint128 liquidity = StateLibrary.getLiquidity(poolManager, id);

        PoolTelemetryState storage state = telemetry[id];

        int24 tickDelta;
        uint256 absTickDelta;
        if (state.initialized) {
            tickDelta = currentTick - state.lastTick;
            absTickDelta = StrategyMath.absInt24(tickDelta);
            state.ewmaAbsTickDelta = StrategyMath.ewma(state.ewmaAbsTickDelta, absTickDelta, ewmaAlphaBps);
        } else {
            tickDelta = 0;
            absTickDelta = 0;
            state.ewmaAbsTickDelta = 0;
            state.initialized = true;
        }

        uint256 volumeProxy = uint256(StrategyMath.absInt128(delta.amount0())) + uint256(StrategyMath.absInt128(delta.amount1()));

        state.lastTick = currentTick;
        state.lastTimestamp = uint64(block.timestamp);
        state.lastVolumeProxy = volumeProxy;
        state.sampleCount += 1;
        state.sequence += 1;

        emit TelemetryEmitted(
            PoolId.unwrap(id),
            currentTick,
            tickDelta,
            liquidity,
            lpFee,
            volumeProxy,
            state.ewmaAbsTickDelta,
            block.timestamp,
            state.sequence
        );

        return (BaseHook.afterSwap.selector, 0);
    }
}
