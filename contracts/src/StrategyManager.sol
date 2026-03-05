// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BalanceDeltaLibrary} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";

import {EasyPosm} from "./libraries/EasyPosm.sol";
import {StrategyMath} from "./libraries/StrategyMath.sol";
import {IStrategyManager} from "./interfaces/IStrategyManager.sol";

contract StrategyManager is IStrategyManager, Ownable, ReentrancyGuard, Pausable {
    using PoolIdLibrary for PoolKey;
    using BalanceDeltaLibrary for BalanceDelta;
    using EasyPosm for IPositionManager;

    error NativeCurrencyUnsupported();
    error InvalidConfig();
    error InvalidRange();
    error InvalidNonce(uint256 provided, uint256 expected);
    error NotExecutor();
    error NotHook();
    error NoActivePosition();

    struct StrategyConfig {
        bytes32 poolId;
        int24 baseRangeWidth;
        int24 lowVolWidth;
        int24 highVolWidth;
        int24 tickMoveThreshold;
        uint32 cooldownSeconds;
        uint64 maxRebalanceGas;
        uint24 lowVolThreshold;
        uint24 highVolThreshold;
    }

    struct TelemetryWindow {
        int24 lastTick;
        uint256 rollingAbsTickDelta;
        uint32 sampleCount;
        uint64 lastRebalanceTime;
        int24 lastRebalanceTick;
    }

    struct RebalancePlan {
        int24 newLowerTick;
        int24 newUpperTick;
        uint8 reasonRegime;
        uint256 nonce;
    }

    struct PositionState {
        uint256 tokenId;
        int24 lowerTick;
        int24 upperTick;
        uint128 liquidity;
    }

    struct SlippageBounds {
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 amount0Max;
        uint256 amount1Max;
    }

    struct RebalanceRuntime {
        uint256 oldTokenId;
        uint128 liquidity;
        SlippageBounds bounds;
        uint256 deadline;
        uint256 idle0;
        uint256 idle1;
        uint256 amount0Max;
        uint256 amount1Max;
        BalanceDelta delta;
    }

    bytes32 public constant REASON_REPLAY = keccak256("REPLAY");
    bytes32 public constant REASON_COOLDOWN = keccak256("COOLDOWN");
    bytes32 public constant REASON_MIN_TICK_MOVE = keccak256("MIN_TICK_MOVE");
    bytes32 public constant REASON_ZERO_LIQUIDITY = keccak256("ZERO_LIQUIDITY");
    bytes32 public constant REASON_INSUFFICIENT_IDLE = keccak256("INSUFFICIENT_IDLE");

    IPoolManager public immutable poolManager;
    IPositionManager public immutable positionManager;
    IPermit2 public immutable permit2;

    PoolKey public poolKey;
    bytes32 public immutable poolId;

    address public immutable token0;
    address public immutable token1;

    address public executor;
    address public hook;

    StrategyConfig public config;
    TelemetryWindow public telemetryWindow;
    PositionState public positionState;

    mapping(address => uint256) public shares;
    uint256 public totalShares;

    uint256 public expectedNonce;

    event ConfigUpdated(StrategyConfig config);
    event ExecutorUpdated(address indexed executor);
    event HookUpdated(address indexed hook);
    event Deposited(address indexed user, address indexed receiver, uint256 amount0, uint256 amount1, uint256 sharesOut);
    event Withdrawn(address indexed user, address indexed receiver, uint256 amount0, uint256 amount1, uint256 sharesBurned);
    event PositionInitialized(uint256 indexed tokenId, int24 lowerTick, int24 upperTick, uint128 liquidity);
    event TelemetrySynced(int24 tick, uint256 rollingAbsTickDelta, uint32 sampleCount);
    event RebalanceExecuted(
        bytes32 indexed poolId,
        uint256 indexed oldTokenId,
        uint256 indexed newTokenId,
        int24 lowerTick,
        int24 upperTick,
        uint256 nonce,
        int24 observedTick,
        int128 amount0Delta,
        int128 amount1Delta
    );
    event RebalanceSkipped(bytes32 indexed poolId, uint256 indexed nonce, bytes32 reason, int24 observedTick, uint64 timestamp);

    modifier onlyExecutor() {
        if (msg.sender != executor) revert NotExecutor();
        _;
    }

    modifier onlyHook() {
        if (msg.sender != hook) revert NotHook();
        _;
    }

    constructor(
        IPoolManager _poolManager,
        IPositionManager _positionManager,
        IPermit2 _permit2,
        PoolKey memory _poolKey,
        StrategyConfig memory initialConfig,
        address initialOwner
    ) Ownable(initialOwner) {
        poolManager = _poolManager;
        positionManager = _positionManager;
        permit2 = _permit2;
        poolKey = _poolKey;
        poolId = PoolId.unwrap(_poolKey.toId());

        token0 = Currency.unwrap(_poolKey.currency0);
        token1 = Currency.unwrap(_poolKey.currency1);

        if (token0 == address(0) || token1 == address(0)) revert NativeCurrencyUnsupported();

        hook = address(_poolKey.hooks);
        _setConfig(initialConfig);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function setExecutor(address newExecutor) external onlyOwner {
        executor = newExecutor;
        emit ExecutorUpdated(newExecutor);
    }

    function setHook(address newHook) external onlyOwner {
        hook = newHook;
        emit HookUpdated(newHook);
    }

    function setConfig(StrategyConfig calldata newConfig) external onlyOwner {
        _setConfig(newConfig);
    }

    function deposit(uint256 amount0, uint256 amount1, address receiver)
        external
        nonReentrant
        whenNotPaused
        returns (uint256 sharesOut)
    {
        if (receiver == address(0)) revert InvalidConfig();
        if (amount0 == 0 && amount1 == 0) revert InvalidConfig();

        uint256 assets = amount0 + amount1;
        uint256 managed = totalManagedAssets();

        if (totalShares == 0 || managed == 0) {
            sharesOut = assets;
        } else {
            sharesOut = (assets * totalShares) / managed;
        }

        if (sharesOut == 0) revert InvalidConfig();

        if (amount0 > 0) IERC20(token0).transferFrom(msg.sender, address(this), amount0);
        if (amount1 > 0) IERC20(token1).transferFrom(msg.sender, address(this), amount1);

        shares[receiver] += sharesOut;
        totalShares += sharesOut;

        emit Deposited(msg.sender, receiver, amount0, amount1, sharesOut);
    }

    function withdraw(uint256 shareAmount, address receiver)
        external
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        if (shareAmount == 0 || receiver == address(0)) revert InvalidConfig();
        if (shareAmount > shares[msg.sender]) revert InvalidConfig();

        uint256 idle0 = IERC20(token0).balanceOf(address(this));
        uint256 idle1 = IERC20(token1).balanceOf(address(this));

        amount0 = (idle0 * shareAmount) / totalShares;
        amount1 = (idle1 * shareAmount) / totalShares;

        shares[msg.sender] -= shareAmount;
        totalShares -= shareAmount;

        if (amount0 > 0) IERC20(token0).transfer(receiver, amount0);
        if (amount1 > 0) IERC20(token1).transfer(receiver, amount1);

        emit Withdrawn(msg.sender, receiver, amount0, amount1, shareAmount);
    }

    function initializePosition(int24 lowerTick, int24 upperTick, uint128 liquidity, uint256 amount0Max, uint256 amount1Max)
        external
        onlyOwner
        nonReentrant
        whenNotPaused
        returns (uint256 tokenId)
    {
        if (positionState.tokenId != 0) revert InvalidConfig();
        _validateRange(lowerTick, upperTick);

        _ensureApprovals();

        (tokenId,) = positionManager.mint(
            poolKey,
            lowerTick,
            upperTick,
            liquidity,
            amount0Max,
            amount1Max,
            address(this),
            block.timestamp + 1,
            bytes("")
        );

        positionState = PositionState({tokenId: tokenId, lowerTick: lowerTick, upperTick: upperTick, liquidity: liquidity});
        telemetryWindow.lastRebalanceTick = (lowerTick + upperTick) / 2;
        telemetryWindow.lastRebalanceTime = uint64(block.timestamp);

        emit PositionInitialized(tokenId, lowerTick, upperTick, liquidity);
    }

    function syncTelemetryWindow(int24 tick, uint256 rollingAbsTickDelta) external {
        if (msg.sender != hook && msg.sender != owner()) revert NotHook();

        telemetryWindow.lastTick = tick;
        telemetryWindow.rollingAbsTickDelta = rollingAbsTickDelta;
        telemetryWindow.sampleCount += 1;

        emit TelemetrySynced(tick, rollingAbsTickDelta, telemetryWindow.sampleCount);
    }

    function previewRange(int24 currentTick, uint256 volatilityMetric)
        public
        view
        returns (int24 lowerTick, int24 upperTick, uint8 regime)
    {
        regime = StrategyMath.classify(volatilityMetric, config.lowVolThreshold, config.highVolThreshold);

        int24 width;
        if (regime == 0) {
            width = config.lowVolWidth;
        } else if (regime == 2) {
            width = config.highVolWidth;
        } else {
            width = config.baseRangeWidth;
        }

        (lowerTick, upperTick) = StrategyMath.boundedRange(currentTick, width, poolKey.tickSpacing);
    }

    function executeRebalance(int24 newLowerTick, int24 newUpperTick, uint256 nonce, bytes calldata extra)
        external
        onlyExecutor
        nonReentrant
        whenNotPaused
        returns (uint256 newTokenId)
    {
        uint256 expected = expectedNonce;
        if (nonce < expected) {
            emit RebalanceSkipped(poolId, nonce, REASON_REPLAY, telemetryWindow.lastTick, uint64(block.timestamp));
            return positionState.tokenId;
        }
        if (nonce > expected) {
            revert InvalidNonce(nonce, expected);
        }
        if (positionState.tokenId == 0) revert NoActivePosition();

        _validateRange(newLowerTick, newUpperTick);

        (, int24 currentTick,,) = StateLibrary.getSlot0(poolManager, PoolId.wrap(poolId));

        if (block.timestamp < uint256(telemetryWindow.lastRebalanceTime) + config.cooldownSeconds) {
            emit RebalanceSkipped(poolId, nonce, REASON_COOLDOWN, currentTick, uint64(block.timestamp));
            return positionState.tokenId;
        }

        uint256 tickMove = StrategyMath.absInt24(currentTick - telemetryWindow.lastRebalanceTick);
        if (tickMove < uint256(uint24(config.tickMoveThreshold))) {
            emit RebalanceSkipped(poolId, nonce, REASON_MIN_TICK_MOVE, currentTick, uint64(block.timestamp));
            return positionState.tokenId;
        }

        _ensureApprovals();

        RebalanceRuntime memory rt;
        rt.oldTokenId = positionState.tokenId;
        rt.liquidity = positionManager.getPositionLiquidity(rt.oldTokenId);

        if (rt.liquidity == 0) {
            emit RebalanceSkipped(poolId, nonce, REASON_ZERO_LIQUIDITY, currentTick, uint64(block.timestamp));
            return rt.oldTokenId;
        }

        rt.bounds = _decodeSlippage(extra);
        rt.deadline = block.timestamp + 300;

        positionManager.decreaseLiquidity(
            rt.oldTokenId, rt.liquidity, rt.bounds.amount0Min, rt.bounds.amount1Min, address(this), rt.deadline, bytes("")
        );
        positionManager.burn(
            rt.oldTokenId, rt.bounds.amount0Min, rt.bounds.amount1Min, address(this), rt.deadline, bytes("")
        );

        rt.idle0 = IERC20(token0).balanceOf(address(this));
        rt.idle1 = IERC20(token1).balanceOf(address(this));

        rt.amount0Max = rt.bounds.amount0Max < rt.idle0 ? rt.bounds.amount0Max : rt.idle0;
        rt.amount1Max = rt.bounds.amount1Max < rt.idle1 ? rt.bounds.amount1Max : rt.idle1;

        if (rt.amount0Max == 0 && rt.amount1Max == 0) {
            emit RebalanceSkipped(poolId, nonce, REASON_INSUFFICIENT_IDLE, currentTick, uint64(block.timestamp));
            return rt.oldTokenId;
        }

        (newTokenId, rt.delta) = positionManager.mint(
            poolKey,
            newLowerTick,
            newUpperTick,
            rt.liquidity,
            rt.amount0Max,
            rt.amount1Max,
            address(this),
            rt.deadline,
            bytes("")
        );

        positionState = PositionState({
            tokenId: newTokenId,
            lowerTick: newLowerTick,
            upperTick: newUpperTick,
            liquidity: rt.liquidity
        });

        telemetryWindow.lastRebalanceTime = uint64(block.timestamp);
        telemetryWindow.lastRebalanceTick = currentTick;
        telemetryWindow.lastTick = currentTick;

        expectedNonce = nonce + 1;

        emit RebalanceExecuted(
            poolId,
            rt.oldTokenId,
            newTokenId,
            newLowerTick,
            newUpperTick,
            nonce,
            currentTick,
            rt.delta.amount0(),
            rt.delta.amount1()
        );
    }

    function totalManagedAssets() public view returns (uint256) {
        uint256 idle0 = IERC20(token0).balanceOf(address(this));
        uint256 idle1 = IERC20(token1).balanceOf(address(this));
        return idle0 + idle1;
    }

    function _ensureApprovals() internal {
        IERC20(token0).approve(address(permit2), type(uint256).max);
        IERC20(token1).approve(address(permit2), type(uint256).max);

        permit2.approve(token0, address(positionManager), type(uint160).max, type(uint48).max);
        permit2.approve(token1, address(positionManager), type(uint160).max, type(uint48).max);
    }

    function _setConfig(StrategyConfig memory newConfig) internal {
        if (newConfig.lowVolWidth <= 0 || newConfig.baseRangeWidth <= 0 || newConfig.highVolWidth <= 0) {
            revert InvalidConfig();
        }
        if (!(newConfig.lowVolWidth <= newConfig.baseRangeWidth && newConfig.baseRangeWidth <= newConfig.highVolWidth)) {
            revert InvalidConfig();
        }
        if (newConfig.tickMoveThreshold <= 0 || newConfig.cooldownSeconds == 0) revert InvalidConfig();
        if (newConfig.lowVolThreshold > newConfig.highVolThreshold) revert InvalidConfig();

        newConfig.poolId = poolId;
        config = newConfig;

        emit ConfigUpdated(newConfig);
    }

    function _validateRange(int24 lowerTick, int24 upperTick) internal view {
        if (lowerTick >= upperTick) revert InvalidRange();
        if (lowerTick % poolKey.tickSpacing != 0) revert InvalidRange();
        if (upperTick % poolKey.tickSpacing != 0) revert InvalidRange();

        int24 halfWidth = (upperTick - lowerTick) / 2;
        if (halfWidth < config.lowVolWidth || halfWidth > config.highVolWidth) revert InvalidRange();
    }

    function _decodeSlippage(bytes calldata extra) internal pure returns (SlippageBounds memory bounds) {
        if (extra.length == 0) {
            return SlippageBounds({
                amount0Min: 0,
                amount1Min: 0,
                amount0Max: type(uint256).max,
                amount1Max: type(uint256).max
            });
        }

        bounds = abi.decode(extra, (SlippageBounds));

        if (bounds.amount0Max == 0) bounds.amount0Max = type(uint256).max;
        if (bounds.amount1Max == 0) bounds.amount1Max = type(uint256).max;
    }
}
