// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";

import {PositionInfo} from "@uniswap/v4-periphery/src/libraries/PositionInfoLibrary.sol";
import {IPositionManager} from "@uniswap/v4-periphery/src/interfaces/IPositionManager.sol";
import {Actions} from "@uniswap/v4-periphery/src/libraries/Actions.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";

import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

import {StrategyManager} from "../src/StrategyManager.sol";

contract MockPoolManager {
    int24 public currentTick;
    uint24 public lpFee = 3000;
    uint160 public sqrtPriceX96 = uint160(1 << 96);

    function setTick(int24 tick_) external {
        currentTick = tick_;
    }

    function extsload(bytes32) external view returns (bytes32 data) {
        uint24 tickBits = uint24(uint256(int256(currentTick)));
        data = bytes32(uint256(sqrtPriceX96) | (uint256(tickBits) << 160) | (uint256(lpFee) << 208));
    }
}

contract MockPermit2 {
    struct Approval {
        address token;
        address spender;
        uint160 amount;
        uint48 expiration;
    }

    Approval public lastApproval;
    uint256 public approvals;

    function approve(address token, address spender, uint160 amount, uint48 expiration) external {
        lastApproval = Approval({token: token, spender: spender, amount: amount, expiration: expiration});
        approvals++;
    }
}

contract MockPositionManager {
    struct PositionRecord {
        PoolKey key;
        uint128 liquidity;
        bool exists;
    }

    uint256 public nextId = 1;
    mapping(uint256 => PositionRecord) internal positions;

    address public token0;
    address public token1;
    uint256 public payout0;
    uint256 public payout1;

    uint256 public lastMintAmount0Max;
    uint256 public lastMintAmount1Max;
    int24 public lastMintLower;
    int24 public lastMintUpper;
    uint256 public mintCalls;
    uint256 public decreaseCalls;
    uint256 public burnCalls;

    function setTokens(address token0_, address token1_) external {
        token0 = token0_;
        token1 = token1_;
    }

    function setPayout(uint256 payout0_, uint256 payout1_) external {
        payout0 = payout0_;
        payout1 = payout1_;
    }

    function setLiquidity(uint256 tokenId, uint128 liquidity) external {
        positions[tokenId].liquidity = liquidity;
        positions[tokenId].exists = true;
    }

    function nextTokenId() external view returns (uint256) {
        return nextId;
    }

    function getPositionLiquidity(uint256 tokenId) external view returns (uint128 liquidity) {
        return positions[tokenId].liquidity;
    }

    function getPoolAndPositionInfo(uint256 tokenId) external view returns (PoolKey memory, PositionInfo) {
        return (positions[tokenId].key, PositionInfo.wrap(0));
    }

    function modifyLiquiditiesWithoutUnlock(bytes calldata, bytes[] calldata) external payable {}

    function modifyLiquidities(bytes calldata unlockData, uint256) external payable {
        (bytes memory actions, bytes[] memory params) = abi.decode(unlockData, (bytes, bytes[]));
        uint8 action = uint8(actions[0]);

        if (action == uint8(Actions.MINT_POSITION)) {
            _handleMint(params[0]);
        } else if (action == uint8(Actions.DECREASE_LIQUIDITY)) {
            _handleDecrease(params[0], msg.sender);
        } else if (action == uint8(Actions.BURN_POSITION)) {
            _handleBurn(params[0], msg.sender);
        } else if (action == uint8(Actions.INCREASE_LIQUIDITY)) {
            _handleIncrease(params[0]);
        }
    }

    function _handleMint(bytes memory param) internal {
        (
            PoolKey memory key,
            int24 tickLower,
            int24 tickUpper,
            uint256 liquidity,
            uint256 amount0Max,
            uint256 amount1Max,
            address recipient,
            bytes memory hookData
        ) = abi.decode(param, (PoolKey, int24, int24, uint256, uint256, uint256, address, bytes));

        uint256 tokenId = nextId;
        nextId = tokenId + 1;
        positions[tokenId] = PositionRecord({key: key, liquidity: uint128(liquidity), exists: true});

        lastMintLower = tickLower;
        lastMintUpper = tickUpper;
        lastMintAmount0Max = amount0Max;
        lastMintAmount1Max = amount1Max;
        mintCalls++;

        recipient;
        hookData;
    }

    function _handleIncrease(bytes memory param) internal {
        (uint256 tokenId, uint256 liquidityToAdd,,,) = abi.decode(param, (uint256, uint256, uint256, uint256, bytes));
        positions[tokenId].liquidity += uint128(liquidityToAdd);
    }

    function _handleDecrease(bytes memory param, address recipient) internal {
        (uint256 tokenId, uint256 liquidityToRemove,,,) = abi.decode(param, (uint256, uint256, uint256, uint256, bytes));

        uint128 current = positions[tokenId].liquidity;
        if (liquidityToRemove >= current) {
            positions[tokenId].liquidity = 0;
        } else {
            positions[tokenId].liquidity = current - uint128(liquidityToRemove);
        }

        _pay(recipient);
        decreaseCalls++;
    }

    function _handleBurn(bytes memory param, address recipient) internal {
        (uint256 tokenId,,,,) = abi.decode(param, (uint256, uint256, uint256, uint256, bytes));
        positions[tokenId].liquidity = 0;

        _pay(recipient);
        burnCalls++;
    }

    function _pay(address recipient) internal {
        if (payout0 > 0) MockERC20(token0).mint(recipient, payout0);
        if (payout1 > 0) MockERC20(token1).mint(recipient, payout1);
    }
}

contract StrategyManagerHarness is StrategyManager {
    constructor(
        IPoolManager _poolManager,
        IPositionManager _positionManager,
        IPermit2 _permit2,
        PoolKey memory _poolKey,
        StrategyConfig memory initialConfig,
        address initialOwner
    ) StrategyManager(_poolManager, _positionManager, _permit2, _poolKey, initialConfig, initialOwner) {}

    function hookGate() external onlyHook {}

    function validateRangeHarness(int24 lowerTick, int24 upperTick) external view {
        _validateRange(lowerTick, upperTick);
    }

    function decodeSlippageHarness(bytes calldata extra) external pure returns (SlippageBounds memory) {
        return _decodeSlippage(extra);
    }

    function setExpectedNonceHarness(uint256 nonce) external {
        expectedNonce = nonce;
    }

    function setTelemetryWindowHarness(
        int24 lastTick,
        uint256 rollingAbsTickDelta,
        uint32 sampleCount,
        uint64 lastRebalanceTime,
        int24 lastRebalanceTick
    ) external {
        telemetryWindow = TelemetryWindow({
            lastTick: lastTick,
            rollingAbsTickDelta: rollingAbsTickDelta,
            sampleCount: sampleCount,
            lastRebalanceTime: lastRebalanceTime,
            lastRebalanceTick: lastRebalanceTick
        });
    }

    function setPositionStateHarness(uint256 tokenId, int24 lowerTick, int24 upperTick, uint128 liquidity) external {
        positionState = PositionState({tokenId: tokenId, lowerTick: lowerTick, upperTick: upperTick, liquidity: liquidity});
    }
}

contract StrategyManagerCoverageTest is Test {
    MockPoolManager internal poolManager;
    MockPositionManager internal positionManager;
    MockPermit2 internal permit2;

    MockERC20 internal token0;
    MockERC20 internal token1;

    StrategyManagerHarness internal strategy;
    PoolKey internal poolKey;

    address internal constant HOOK_ADDR = address(0xBEEF);

    function setUp() public {
        poolManager = new MockPoolManager();
        positionManager = new MockPositionManager();
        permit2 = new MockPermit2();

        token0 = new MockERC20("Token0", "TK0", 18);
        token1 = new MockERC20("Token1", "TK1", 18);

        token0.mint(address(this), 1_000_000e18);
        token1.mint(address(this), 1_000_000e18);

        poolKey = PoolKey({
            currency0: Currency.wrap(address(token0)),
            currency1: Currency.wrap(address(token1)),
            fee: 3000,
            tickSpacing: 60,
            hooks: IHooks(HOOK_ADDR)
        });

        strategy = new StrategyManagerHarness(
            IPoolManager(address(poolManager)),
            IPositionManager(address(positionManager)),
            IPermit2(address(permit2)),
            poolKey,
            _defaultConfig(),
            address(this)
        );

        positionManager.setTokens(address(token0), address(token1));
        strategy.setExecutor(address(this));

        token0.approve(address(strategy), type(uint256).max);
        token1.approve(address(strategy), type(uint256).max);
    }

    function testConstructorRevertsNativeCurrency() public {
        PoolKey memory invalidKey = PoolKey({
            currency0: Currency.wrap(address(0)),
            currency1: Currency.wrap(address(token1)),
            fee: 3000,
            tickSpacing: 60,
            hooks: IHooks(HOOK_ADDR)
        });

        vm.expectRevert(StrategyManager.NativeCurrencyUnsupported.selector);
        new StrategyManagerHarness(
            IPoolManager(address(poolManager)),
            IPositionManager(address(positionManager)),
            IPermit2(address(permit2)),
            invalidKey,
            _defaultConfig(),
            address(this)
        );
    }

    function testOwnerSettersPauseAndUnpause() public {
        strategy.setExecutor(address(0x1234));
        strategy.setHook(address(0x5678));
        assertEq(strategy.executor(), address(0x1234));
        assertEq(strategy.hook(), address(0x5678));

        strategy.pause();
        assertTrue(strategy.paused());

        strategy.unpause();
        assertFalse(strategy.paused());
    }

    function testSettersOnlyOwnerRevert() public {
        vm.prank(address(0x9999));
        vm.expectRevert();
        strategy.setExecutor(address(0x1));

        vm.prank(address(0x9999));
        vm.expectRevert();
        strategy.setHook(address(0x2));

        vm.prank(address(0x9999));
        vm.expectRevert();
        strategy.pause();
    }

    function testSetConfigValidation() public {
        StrategyManager.StrategyConfig memory cfg = _defaultConfig();

        cfg.lowVolWidth = 0;
        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.setConfig(cfg);

        cfg = _defaultConfig();
        cfg.lowVolWidth = 300;
        cfg.baseRangeWidth = 200;
        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.setConfig(cfg);

        cfg = _defaultConfig();
        cfg.tickMoveThreshold = 0;
        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.setConfig(cfg);

        cfg = _defaultConfig();
        cfg.lowVolThreshold = 99;
        cfg.highVolThreshold = 10;
        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.setConfig(cfg);

        cfg = _defaultConfig();
        cfg.lowVolThreshold = 9;
        cfg.highVolThreshold = 90;
        strategy.setConfig(cfg);
        (,,,,,,, uint24 lowVolThreshold, uint24 highVolThreshold) = strategy.config();
        assertEq(lowVolThreshold, 9);
        assertEq(highVolThreshold, 90);
    }

    function testDepositWithdrawAndManagedAssets() public {
        uint256 shares0 = strategy.deposit(100e18, 50e18, address(this));
        assertEq(shares0, 150e18);
        assertEq(strategy.totalManagedAssets(), 150e18);

        uint256 shares1 = strategy.deposit(50e18, 50e18, address(this));
        assertEq(shares1, 100e18);
        assertEq(strategy.totalShares(), 250e18);

        (uint256 out0, uint256 out1) = strategy.withdraw(125e18, address(this));
        assertEq(out0, 75e18);
        assertEq(out1, 50e18);
        assertEq(strategy.totalShares(), 125e18);
    }

    function testDepositRevertsInvalidInputs() public {
        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.deposit(0, 0, address(this));

        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.deposit(1, 0, address(0));
    }

    function testDepositRevertsIfSharesOutZero() public {
        strategy.deposit(1e18, 0, address(this));
        token0.mint(address(strategy), type(uint128).max);

        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.deposit(1, 0, address(this));
    }

    function testWithdrawRevertsInvalidInputs() public {
        strategy.deposit(10e18, 5e18, address(this));

        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.withdraw(0, address(this));

        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.withdraw(1e18, address(0));

        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.withdraw(999e18, address(this));
    }

    function testInitializePositionAndDuplicateInitReverts() public {
        uint256 tokenId = strategy.initializePosition(-120, 120, 1_000, 10e18, 10e18);
        assertEq(tokenId, 1);

        (uint256 storedId, int24 lower, int24 upper, uint128 liquidity) = strategy.positionState();
        assertEq(storedId, 1);
        assertEq(lower, -120);
        assertEq(upper, 120);
        assertEq(liquidity, 1_000);

        vm.expectRevert(StrategyManager.InvalidConfig.selector);
        strategy.initializePosition(-120, 120, 1_000, 10e18, 10e18);
    }

    function testSyncTelemetryWindowAuth() public {
        vm.prank(address(0x1234));
        vm.expectRevert(StrategyManager.NotHook.selector);
        strategy.syncTelemetryWindow(10, 20);

        strategy.syncTelemetryWindow(10, 20);
        (int24 lastTick, uint256 rollingAbsTickDelta, uint32 sampleCount,,) = strategy.telemetryWindow();
        assertEq(lastTick, 10);
        assertEq(rollingAbsTickDelta, 20);
        assertEq(sampleCount, 1);

        strategy.setHook(address(0xCAFE));
        vm.prank(address(0xCAFE));
        strategy.syncTelemetryWindow(20, 99);
        (lastTick, rollingAbsTickDelta, sampleCount,,) = strategy.telemetryWindow();
        assertEq(lastTick, 20);
        assertEq(rollingAbsTickDelta, 99);
        assertEq(sampleCount, 2);
    }

    function testOnlyHookModifierHarness() public {
        strategy.setHook(address(0xA11CE));

        vm.prank(address(0xB0B));
        vm.expectRevert(StrategyManager.NotHook.selector);
        strategy.hookGate();

        vm.prank(address(0xA11CE));
        strategy.hookGate();
    }

    function testPreviewRangeRegimes() public {
        (int24 lowL, int24 lowU, uint8 lowRegime) = strategy.previewRange(123, 1);
        (int24 midL, int24 midU, uint8 midRegime) = strategy.previewRange(123, 20);
        (int24 highL, int24 highU, uint8 highRegime) = strategy.previewRange(123, 200);

        assertEq(lowRegime, 0);
        assertEq(midRegime, 1);
        assertEq(highRegime, 2);

        assertLt(lowL, lowU);
        assertLt(midL, midU);
        assertLt(highL, highU);
    }

    function testValidateRangeHarness() public {
        vm.expectRevert(StrategyManager.InvalidRange.selector);
        strategy.validateRangeHarness(60, 60);

        vm.expectRevert(StrategyManager.InvalidRange.selector);
        strategy.validateRangeHarness(61, 120);

        vm.expectRevert(StrategyManager.InvalidRange.selector);
        strategy.validateRangeHarness(60, 121);

        vm.expectRevert(StrategyManager.InvalidRange.selector);
        strategy.validateRangeHarness(-60, 60);

        vm.expectRevert(StrategyManager.InvalidRange.selector);
        strategy.validateRangeHarness(-600, 600);

        strategy.validateRangeHarness(-120, 120);
    }

    function testDecodeSlippageHarness() public {
        StrategyManager.SlippageBounds memory defaultBounds = strategy.decodeSlippageHarness(bytes(""));
        assertEq(defaultBounds.amount0Min, 0);
        assertEq(defaultBounds.amount1Min, 0);
        assertEq(defaultBounds.amount0Max, type(uint256).max);
        assertEq(defaultBounds.amount1Max, type(uint256).max);

        StrategyManager.SlippageBounds memory provided =
            StrategyManager.SlippageBounds({amount0Min: 1, amount1Min: 2, amount0Max: 0, amount1Max: 0});
        StrategyManager.SlippageBounds memory decoded = strategy.decodeSlippageHarness(abi.encode(provided));
        assertEq(decoded.amount0Min, 1);
        assertEq(decoded.amount1Min, 2);
        assertEq(decoded.amount0Max, type(uint256).max);
        assertEq(decoded.amount1Max, type(uint256).max);

        provided = StrategyManager.SlippageBounds({amount0Min: 1, amount1Min: 2, amount0Max: 33, amount1Max: 44});
        decoded = strategy.decodeSlippageHarness(abi.encode(provided));
        assertEq(decoded.amount0Max, 33);
        assertEq(decoded.amount1Max, 44);
    }

    function testExecuteRebalanceRevertsNotExecutor() public {
        _initPosition();
        strategy.setExecutor(address(0xABCD));

        vm.expectRevert(StrategyManager.NotExecutor.selector);
        strategy.executeRebalance(-180, 180, 0, bytes(""));
    }

    function testExecuteRebalanceReplaySkips() public {
        _initPosition();
        strategy.setExpectedNonceHarness(2);

        (uint256 oldTokenId,,,) = strategy.positionState();
        uint256 returned = strategy.executeRebalance(-180, 180, 1, bytes(""));

        assertEq(returned, oldTokenId);
        assertEq(strategy.expectedNonce(), 2);
    }

    function testExecuteRebalanceInvalidNonceReverts() public {
        _initPosition();
        vm.expectRevert(abi.encodeWithSelector(StrategyManager.InvalidNonce.selector, uint256(1), uint256(0)));
        strategy.executeRebalance(-180, 180, 1, bytes(""));
    }

    function testExecuteRebalanceNoActivePositionReverts() public {
        vm.expectRevert(StrategyManager.NoActivePosition.selector);
        strategy.executeRebalance(-180, 180, 0, bytes(""));
    }

    function testExecuteRebalanceCooldownSkips() public {
        _initPosition();
        poolManager.setTick(300);

        (uint256 oldTokenId,,,) = strategy.positionState();
        uint256 returned = strategy.executeRebalance(-180, 180, 0, bytes(""));
        assertEq(returned, oldTokenId);
        assertEq(strategy.expectedNonce(), 0);
    }

    function testExecuteRebalanceMinTickMoveSkips() public {
        _initPosition();
        vm.warp(block.timestamp + 5);
        poolManager.setTick(0);

        (uint256 oldTokenId,,,) = strategy.positionState();
        uint256 returned = strategy.executeRebalance(-180, 180, 0, bytes(""));
        assertEq(returned, oldTokenId);
        assertEq(strategy.expectedNonce(), 0);
    }

    function testExecuteRebalanceZeroLiquiditySkips() public {
        _initPosition();
        vm.warp(block.timestamp + 5);
        poolManager.setTick(300);

        (uint256 oldTokenId,,,) = strategy.positionState();
        positionManager.setLiquidity(oldTokenId, 0);

        uint256 returned = strategy.executeRebalance(-180, 180, 0, bytes(""));
        assertEq(returned, oldTokenId);
        assertEq(strategy.expectedNonce(), 0);
    }

    function testExecuteRebalanceInsufficientIdleSkips() public {
        _initPosition();
        vm.warp(block.timestamp + 5);
        poolManager.setTick(300);
        positionManager.setPayout(0, 0);

        StrategyManager.SlippageBounds memory bounds =
            StrategyManager.SlippageBounds({amount0Min: 0, amount1Min: 0, amount0Max: 1, amount1Max: 1});
        (uint256 oldTokenId,,,) = strategy.positionState();

        uint256 returned = strategy.executeRebalance(-180, 180, 0, abi.encode(bounds));
        assertEq(returned, oldTokenId);
        assertEq(strategy.expectedNonce(), 0);
    }

    function testExecuteRebalanceSuccessAndSlippageDefaults() public {
        _initPosition();
        vm.warp(block.timestamp + 5);
        poolManager.setTick(300);
        positionManager.setPayout(50e18, 70e18);

        StrategyManager.SlippageBounds memory bounds =
            StrategyManager.SlippageBounds({amount0Min: 0, amount1Min: 0, amount0Max: 0, amount1Max: 0});

        uint256 newTokenId = strategy.executeRebalance(-180, 180, 0, abi.encode(bounds));
        assertEq(newTokenId, 2);
        assertEq(strategy.expectedNonce(), 1);
        assertEq(positionManager.lastMintAmount0Max(), 100e18);
        assertEq(positionManager.lastMintAmount1Max(), 140e18);

        (uint256 tokenId, int24 lower, int24 upper,) = strategy.positionState();
        assertEq(tokenId, 2);
        assertEq(lower, -180);
        assertEq(upper, 180);
    }

    function testFuzzPreviewRangeAlignment(int24 tickRaw, uint32 volatilityRaw) public view {
        int24 tick = int24(bound(tickRaw, -887200, 887200));
        uint256 volatility = volatilityRaw;

        (int24 lower, int24 upper, uint8 regime) = strategy.previewRange(tick, volatility);
        assertLt(lower, upper);
        assertEq(lower % poolKey.tickSpacing, 0);
        assertEq(upper % poolKey.tickSpacing, 0);
        assertLe(regime, 2);
    }

    function testFuzzDepositWithdrawRoundTrip(uint96 amount0Raw, uint96 amount1Raw) public {
        uint256 amount0 = bound(uint256(amount0Raw), 1, 1_000e18);
        uint256 amount1 = bound(uint256(amount1Raw), 1, 1_000e18);

        uint256 sharesOut = strategy.deposit(amount0, amount1, address(this));
        assertGt(sharesOut, 0);

        (uint256 out0, uint256 out1) = strategy.withdraw(sharesOut, address(this));
        assertEq(out0, amount0);
        assertEq(out1, amount1);
        assertEq(strategy.totalShares(), 0);
    }

    function _initPosition() internal {
        uint256 tokenId = strategy.initializePosition(-120, 120, 1_000, 1e18, 1e18);
        positionManager.setLiquidity(tokenId, 1_000);
    }

    function _defaultConfig() internal pure returns (StrategyManager.StrategyConfig memory cfg) {
        cfg = StrategyManager.StrategyConfig({
            poolId: bytes32(0),
            baseRangeWidth: 240,
            lowVolWidth: 120,
            highVolWidth: 480,
            tickMoveThreshold: 10,
            cooldownSeconds: 2,
            maxRebalanceGas: 1_000_000,
            lowVolThreshold: 10,
            highVolThreshold: 40
        });
    }
}
