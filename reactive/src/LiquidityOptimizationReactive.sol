// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReactiveBase} from "./base/ReactiveBase.sol";
import {IReactive} from "./interfaces/IReactive.sol";
import {ReactiveMath} from "./libraries/ReactiveMath.sol";

/// @notice Reactive-side strategy evaluator that listens to hook telemetry and emits authenticated callback payloads.
contract LiquidityOptimizationReactive is ReactiveBase {
    using ReactiveMath for int24;
    error VMOnly();

    bytes32 public constant TELEMETRY_TOPIC0 =
        keccak256("TelemetryEmitted(bytes32,int24,int24,uint128,uint24,uint256,uint256,uint256,uint256)");

    bytes32 public constant REASON_COOLDOWN = keccak256("COOLDOWN");
    bytes32 public constant REASON_MIN_TICK_MOVE = keccak256("MIN_TICK_MOVE");
    bytes32 public constant REASON_RANGE_UNCHANGED = keccak256("RANGE_UNCHANGED");

    struct ReactiveConfig {
        uint256 originChainId;
        uint256 destinationChainId;
        address hook;
        address executor;
        bytes32 poolId;
        int24 tickSpacing;
        uint24 lowVolThreshold;
        uint24 highVolThreshold;
        int24 lowVolWidth;
        int24 midVolWidth;
        int24 highVolWidth;
        int24 minTickMove;
        uint32 cooldownSeconds;
        uint64 callbackGasLimit;
    }

    struct ReactiveWindow {
        int24 lastTick;
        uint256 rollingAbsTickDelta;
        uint32 sampleCount;
        uint64 lastDecisionTime;
        int24 lastRebalanceTick;
        uint256 lastNonce;
        int24 lastLowerTick;
        int24 lastUpperTick;
        uint8 lastRegime;
    }

    struct TelemetryPayload {
        int24 tick;
        int24 tickDelta;
        uint128 liquidity;
        uint24 fee;
        uint256 volume;
        uint256 ewmaAbsTickDelta;
        uint256 timestamp;
        uint256 sequence;
    }

    ReactiveConfig public config;
    ReactiveWindow public window;

    event RegimeUpdated(bytes32 indexed poolId, uint8 indexed regime, uint256 rollingAbsTickDelta, int24 tick);
    event RebalancePlanned(
        bytes32 indexed poolId,
        uint256 indexed nonce,
        uint8 indexed regime,
        int24 lowerTick,
        int24 upperTick,
        int24 observedTick,
        uint256 rollingAbsTickDelta
    );
    event RebalanceSkipped(bytes32 indexed poolId, uint256 indexed nonce, bytes32 reason, int24 observedTick);

    modifier vmOnly() {
        if (!vm) revert VMOnly();
        _;
    }

    constructor(ReactiveConfig memory cfg) payable {
        config = cfg;

        if (!vm) {
            service.subscribe(
                cfg.originChainId,
                cfg.hook,
                uint256(TELEMETRY_TOPIC0),
                uint256(cfg.poolId),
                REACTIVE_IGNORE,
                REACTIVE_IGNORE
            );
        }
    }

    function react(IReactive.LogRecord calldata log) external vmOnly {
        if (log.chain_id != config.originChainId) return;
        if (log._contract != config.hook) return;
        if (bytes32(log.topic_0) != TELEMETRY_TOPIC0) return;
        if (bytes32(log.topic_1) != config.poolId) return;

        TelemetryPayload memory telemetry = abi.decode(log.data, (TelemetryPayload));
        int24 tick = telemetry.tick;
        uint256 ewmaAbsTickDelta = telemetry.ewmaAbsTickDelta;

        window.lastTick = tick;
        window.rollingAbsTickDelta = ewmaAbsTickDelta;
        window.sampleCount += 1;

        uint8 regime = ReactiveMath.classify(ewmaAbsTickDelta, config.lowVolThreshold, config.highVolThreshold);

        if (regime != window.lastRegime) {
            window.lastRegime = regime;
            emit RegimeUpdated(config.poolId, regime, ewmaAbsTickDelta, tick);
        }

        if (block.timestamp < uint256(window.lastDecisionTime) + config.cooldownSeconds) {
            emit RebalanceSkipped(config.poolId, window.lastNonce, REASON_COOLDOWN, tick);
            return;
        }

        if (ReactiveMath.absInt24(tick - window.lastRebalanceTick) < uint256(uint24(config.minTickMove))) {
            emit RebalanceSkipped(config.poolId, window.lastNonce, REASON_MIN_TICK_MOVE, tick);
            return;
        }

        int24 halfWidth =
            regime == 0 ? config.lowVolWidth : (regime == 2 ? config.highVolWidth : config.midVolWidth);

        (int24 lowerTick, int24 upperTick) = ReactiveMath.toRange(tick, halfWidth, config.tickSpacing);

        if (lowerTick == window.lastLowerTick && upperTick == window.lastUpperTick) {
            emit RebalanceSkipped(config.poolId, window.lastNonce, REASON_RANGE_UNCHANGED, tick);
            return;
        }

        uint256 nonce = window.lastNonce + 1;
        window.lastNonce = nonce;
        window.lastDecisionTime = uint64(block.timestamp);
        window.lastRebalanceTick = tick;
        window.lastLowerTick = lowerTick;
        window.lastUpperTick = upperTick;

        bytes memory callbackPayload = abi.encodeWithSignature(
            "rebalance(address,bytes32,int24,int24,uint256,bytes)", address(0), config.poolId, lowerTick, upperTick, nonce, bytes("")
        );

        emit RebalancePlanned(config.poolId, nonce, regime, lowerTick, upperTick, tick, ewmaAbsTickDelta);
        emit Callback(config.destinationChainId, config.executor, config.callbackGasLimit, callbackPayload);
    }
}
