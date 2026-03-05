// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";

import {ReactiveBase} from "../src/base/ReactiveBase.sol";
import {ReactiveMath} from "../src/libraries/ReactiveMath.sol";
import {LiquidityOptimizationReactive} from "../src/LiquidityOptimizationReactive.sol";
import {IReactive} from "../src/interfaces/IReactive.sol";

contract ReactiveBaseHarness is ReactiveBase {
    function react(IReactive.LogRecord calldata) external override {}

    function setVmMode(bool vmMode) external {
        vm = vmMode;
    }
}

contract SystemContractHarness {
    uint256 public subscribeCount;
    uint256 public nextDebt;
    bool public revertOnSubscribe;

    function subscribe(uint256, address, uint256, uint256, uint256, uint256) external {
        if (revertOnSubscribe) revert("subscribe failed");
        subscribeCount++;
    }

    function debt(address) external view returns (uint256) {
        return nextDebt;
    }

    function setDebt(uint256 amount) external {
        nextDebt = amount;
    }

    function setRevertOnSubscribe(bool value) external {
        revertOnSubscribe = value;
    }

    receive() external payable {}
}

contract ReactiveMathHarness {
    function absInt24(int24 value) external pure returns (uint24) {
        return ReactiveMath.absInt24(value);
    }

    function classify(uint256 metric, uint256 lowThreshold, uint256 highThreshold) external pure returns (uint8) {
        return ReactiveMath.classify(metric, lowThreshold, highThreshold);
    }

    function snapToSpacing(int24 tick, int24 tickSpacing) external pure returns (int24) {
        return ReactiveMath.snapToSpacing(tick, tickSpacing);
    }

    function toRange(int24 centerTick, int24 halfWidth, int24 tickSpacing) external pure returns (int24, int24) {
        return ReactiveMath.toRange(centerTick, halfWidth, tickSpacing);
    }
}

contract LiquidityOptimizationReactiveTest is Test {
    address internal constant SERVICE_ADDR = 0x0000000000000000000000000000000000fffFfF;

    LiquidityOptimizationReactive internal reactive;
    ReactiveBaseHarness internal baseHarness;
    ReactiveMathHarness internal mathHarness;

    LiquidityOptimizationReactive.ReactiveConfig internal cfg;

    function setUp() public {
        cfg = LiquidityOptimizationReactive.ReactiveConfig({
            originChainId: block.chainid,
            destinationChainId: 11155111,
            hook: address(0x1111),
            executor: address(0x2222),
            poolId: keccak256("pool"),
            tickSpacing: 60,
            lowVolThreshold: 10,
            highVolThreshold: 40,
            lowVolWidth: 180,
            midVolWidth: 300,
            highVolWidth: 900,
            minTickMove: 1,
            cooldownSeconds: 1,
            callbackGasLimit: 1_200_000
        });

        reactive = new LiquidityOptimizationReactive(cfg);
        baseHarness = new ReactiveBaseHarness();
        mathHarness = new ReactiveMathHarness();
    }

    function testReactiveBasePayAndReceive() public {
        assertTrue(baseHarness.vm());
        vm.expectRevert(ReactiveBase.AuthorizedSenderOnly.selector);
        baseHarness.pay(1);

        vm.deal(address(baseHarness), 2);
        vm.prank(SERVICE_ADDR);
        baseHarness.pay(1);
        assertEq(baseHarness.lastPaidAmount(), 1);

        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);
        stub = SystemContractHarness(payable(SERVICE_ADDR));
        stub.setDebt(1);

        vm.deal(address(baseHarness), 2);
        baseHarness.coverDebt();
        assertEq(baseHarness.lastPaidAmount(), 1);

        baseHarness.setVmMode(false);
        assertFalse(baseHarness.vm());

        (bool ok,) = address(baseHarness).call{value: 1 wei}("");
        assertTrue(ok);
    }

    function testConstructorHasNoSubscribeSideEffects() public {
        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);

        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive(cfg);
        assertFalse(deployed.vm());
        assertEq(SystemContractHarness(payable(SERVICE_ADDR)).subscribeCount(), 0);
        assertFalse(deployed.subscriptionsActive());
    }

    function testActivateSubscriptionsStrictSuccess() public {
        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);

        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive(cfg);
        assertFalse(deployed.vm());
        assertEq(SystemContractHarness(payable(SERVICE_ADDR)).subscribeCount(), 0);

        deployed.activateSubscriptions();
        assertEq(SystemContractHarness(payable(SERVICE_ADDR)).subscribeCount(), 1);
        assertTrue(deployed.subscriptionsActive());
    }

    function testActivateSubscriptionsRevertsOnSubscribeFailure() public {
        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);

        SystemContractHarness(payable(SERVICE_ADDR)).setRevertOnSubscribe(true);
        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive(cfg);

        vm.expectRevert(abi.encodeWithSelector(LiquidityOptimizationReactive.SubscriptionActivationFailed.selector, 0));
        deployed.activateSubscriptions();

        assertEq(SystemContractHarness(payable(SERVICE_ADDR)).subscribeCount(), 0);
        assertFalse(deployed.subscriptionsActive());
    }

    function testActivateSubscriptionsOwnerAndModeGuards() public {
        address attacker = address(0xA11CE);

        vm.expectRevert(LiquidityOptimizationReactive.RNOnly.selector);
        reactive.activateSubscriptions();

        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);
        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive(cfg);

        vm.prank(attacker);
        vm.expectRevert(LiquidityOptimizationReactive.OwnerOnly.selector);
        deployed.activateSubscriptions();

        vm.expectRevert(LiquidityOptimizationReactive.InvalidOwner.selector);
        deployed.transferOwnership(address(0));

        deployed.transferOwnership(attacker);
        vm.prank(attacker);
        deployed.transferOwnership(address(this));

        deployed.activateSubscriptions();
        vm.expectRevert(LiquidityOptimizationReactive.SubscriptionsAlreadyActive.selector);
        deployed.activateSubscriptions();
    }

    function testSubscriptionHealthReportsExpectedValues() public {
        // VM mode with no system contract code: debt should be treated as 0.
        (
            bool activeVm,
            uint256 expectedVm,
            uint256 balanceVm,
            uint256 debtVm,
            bool coveredVm
        ) = reactive.subscriptionHealth();
        assertFalse(activeVm);
        assertEq(expectedVm, 1);
        assertEq(balanceVm, 0);
        assertEq(debtVm, 0);
        assertTrue(coveredVm);

        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);
        SystemContractHarness(payable(SERVICE_ADDR)).setDebt(5 ether);

        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive{value: 2 ether}(cfg);
        (bool active1,, uint256 balance1, uint256 debt1, bool covered1) = deployed.subscriptionHealth();
        assertFalse(active1);
        assertEq(balance1, 2 ether);
        assertEq(debt1, 5 ether);
        assertFalse(covered1);

        vm.deal(address(deployed), 8 ether);
        (bool active2,, uint256 balance2, uint256 debt2, bool covered2) = deployed.subscriptionHealth();
        assertFalse(active2);
        assertEq(balance2, 8 ether);
        assertEq(debt2, 5 ether);
        assertTrue(covered2);
    }

    function testReactRevertsWhenNotVmMode() public {
        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);

        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive(cfg);
        IReactive.LogRecord memory log =
            _buildLogWithTopic(cfg.originChainId, cfg.hook, uint256(deployed.TELEMETRY_TOPIC0()), uint256(cfg.poolId), -420, -12, 55);

        vm.expectRevert(LiquidityOptimizationReactive.VMOnly.selector);
        deployed.react(log);
    }

    function testMathCoverage() public view {
        assertEq(mathHarness.absInt24(-7), 7);
        assertEq(mathHarness.absInt24(7), 7);

        assertEq(mathHarness.classify(1, 10, 40), 0);
        assertEq(mathHarness.classify(20, 10, 40), 1);
        assertEq(mathHarness.classify(80, 10, 40), 2);

        assertEq(mathHarness.snapToSpacing(-1, 60), -60);

        (int24 lower, int24 upper) = mathHarness.toRange(0, 0, 60);
        assertEq(lower, -60);
        assertEq(upper, 60);
    }

    function testFuzzMathClassify(uint256 metric, uint32 lowRaw, uint32 highRaw) public view {
        uint256 low = lowRaw;
        uint256 high = highRaw;
        if (low > high) (low, high) = (high, low);

        uint8 regime = mathHarness.classify(metric, low, high);
        assertLe(regime, 2);
        if (metric <= low) assertEq(regime, 0);
        else if (metric >= high) assertEq(regime, 2);
        else assertEq(regime, 1);
    }

    function testFuzzMathRange(int24 centerRaw, int24 widthRaw) public view {
        int24 center = int24(bound(centerRaw, -887200, 887200));
        int24 width = int24(bound(widthRaw, 0, 10_000));
        (int24 lower, int24 upper) = mathHarness.toRange(center, width, cfg.tickSpacing);

        assertLt(lower, upper);
        assertEq(lower % cfg.tickSpacing, 0);
        assertEq(upper % cfg.tickSpacing, 0);
    }

    function testReactIgnoresWrongFilters() public {
        IReactive.LogRecord memory wrongChain =
            _buildTelemetryLog(cfg.originChainId + 1, cfg.hook, cfg.poolId, -420, -12, 55);
        reactive.react(wrongChain);
        assertEq(_sampleCount(), 0);

        IReactive.LogRecord memory wrongHook =
            _buildTelemetryLog(cfg.originChainId, address(0xDEAD), cfg.poolId, -420, -12, 55);
        reactive.react(wrongHook);
        assertEq(_sampleCount(), 0);

        IReactive.LogRecord memory wrongTopic =
            _buildLogWithTopic(cfg.originChainId, cfg.hook, uint256(keccak256("WrongTopic()")), uint256(cfg.poolId), -420, -12, 55);
        reactive.react(wrongTopic);
        assertEq(_sampleCount(), 0);

        IReactive.LogRecord memory wrongPool =
            _buildLogWithTopic(cfg.originChainId, cfg.hook, uint256(reactive.TELEMETRY_TOPIC0()), uint256(keccak256("other")), -420, -12, 55);
        reactive.react(wrongPool);
        assertEq(_sampleCount(), 0);
    }

    function testReactEmitsCallbackAndIncrementsNonce() public {
        IReactive.LogRecord memory log = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -420, -12, 55);

        vm.recordLogs();
        reactive.react(log);

        (,,,,, uint256 nonce,,,) = reactive.window();
        assertEq(nonce, 1);

        Vm.Log[] memory entries = vm.getRecordedLogs();
        assertGt(entries.length, 0);
    }

    function testReactRespectsCooldown() public {
        IReactive.LogRecord memory log = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -420, -12, 55);

        reactive.react(log);
        (,,,,, uint256 nonceAfterFirst,,,) = reactive.window();
        assertEq(nonceAfterFirst, 1);

        reactive.react(log);
        (,,,,, uint256 nonceAfterSecond,,,) = reactive.window();
        assertEq(nonceAfterSecond, 1);
    }

    function testReactMinTickMoveSkip() public {
        IReactive.LogRecord memory log = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -420, -12, 55);
        reactive.react(log);

        vm.warp(block.timestamp + 2);
        IReactive.LogRecord memory smallMove = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -420, -1, 55);
        reactive.react(smallMove);

        (,,,,, uint256 nonceAfter,,,) = reactive.window();
        assertEq(nonceAfter, 1);
    }

    function testReactRangeUnchangedSkip() public {
        IReactive.LogRecord memory first = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -420, -12, 55);
        reactive.react(first);

        vm.warp(block.timestamp + 2);
        IReactive.LogRecord memory sameRange = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -419, 1, 55);
        reactive.react(sameRange);

        (,,,,, uint256 nonceAfter,,,) = reactive.window();
        assertEq(nonceAfter, 1);
    }

    function testReactUpdatesRegimeAndAllowsSecondPlanAfterCooldown() public {
        IReactive.LogRecord memory low = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -420, -12, 5);
        reactive.react(low);

        vm.warp(block.timestamp + 2);
        IReactive.LogRecord memory high = _buildTelemetryLog(cfg.originChainId, cfg.hook, cfg.poolId, -120, 300, 80);
        reactive.react(high);

        (,,,,, uint256 nonce,,, uint8 lastRegime) = reactive.window();
        assertEq(nonce, 2);
        assertEq(lastRegime, 2);
    }

    function testFuzzReactFilterNoMutationWhenMismatched(uint256 chainIdRaw, address hookRaw, bytes32 poolRaw) public {
        uint256 chainId = chainIdRaw;
        address hook = hookRaw;
        bytes32 pool = poolRaw;

        vm.assume(chainId != cfg.originChainId || hook != cfg.hook || pool != cfg.poolId);

        IReactive.LogRecord memory log = _buildTelemetryLog(chainId, hook, pool, -420, -12, 55);
        reactive.react(log);
        assertEq(_sampleCount(), 0);
    }

    function testFuzzSubscriptionHealthDebtCoverage(uint128 balanceRaw, uint128 debtRaw) public {
        SystemContractHarness stub = new SystemContractHarness();
        vm.etch(SERVICE_ADDR, address(stub).code);

        uint256 balance = uint256(balanceRaw);
        uint256 debt = uint256(debtRaw);
        SystemContractHarness(payable(SERVICE_ADDR)).setDebt(debt);

        LiquidityOptimizationReactive deployed = new LiquidityOptimizationReactive(cfg);
        vm.deal(address(deployed), balance);

        (bool active, uint256 expectedCount, uint256 contractBalance, uint256 systemDebt, bool debtCovered) =
            deployed.subscriptionHealth();
        assertFalse(active);
        assertEq(expectedCount, 1);
        assertEq(contractBalance, balance);
        assertEq(systemDebt, debt);
        assertEq(debtCovered, balance >= debt);
    }

    function _buildTelemetryLog(uint256 chainId, address hook, bytes32 poolId, int24 tick, int24 tickDelta, uint256 ewma)
        internal
        view
        returns (IReactive.LogRecord memory log)
    {
        return _buildLogWithTopic(chainId, hook, uint256(reactive.TELEMETRY_TOPIC0()), uint256(poolId), tick, tickDelta, ewma);
    }

    function _buildLogWithTopic(
        uint256 chainId,
        address hook,
        uint256 topic0,
        uint256 topic1,
        int24 tick,
        int24 tickDelta,
        uint256 ewma
    ) internal view returns (IReactive.LogRecord memory log) {
        bytes memory data = abi.encode(
            tick, tickDelta, uint128(1e18), uint24(3000), uint256(1e18), ewma, uint256(block.timestamp), uint256(1)
        );

        log = IReactive.LogRecord({
            chain_id: chainId,
            _contract: hook,
            topic_0: topic0,
            topic_1: topic1,
            topic_2: 0,
            topic_3: 0,
            data: data,
            block_number: block.number,
            op_code: 0,
            block_hash: 0,
            tx_hash: 0,
            log_index: 0
        });
    }

    function _sampleCount() internal view returns (uint32 sampleCount) {
        (,, sampleCount,,,,,,) = reactive.window();
    }
}
