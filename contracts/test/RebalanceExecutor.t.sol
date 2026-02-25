// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {RebalanceExecutor} from "../src/RebalanceExecutor.sol";
import {IStrategyManager} from "../src/interfaces/IStrategyManager.sol";

contract MockStrategyManager is IStrategyManager {
    bytes32 public override poolId;
    uint256 public override expectedNonce;

    bool public called;
    int24 public lastLower;
    int24 public lastUpper;
    uint256 public lastNonce;
    bytes public lastExtra;

    constructor(bytes32 _poolId) {
        poolId = _poolId;
    }

    function setExpectedNonce(uint256 nonce) external {
        expectedNonce = nonce;
    }

    function executeRebalance(int24 newLowerTick, int24 newUpperTick, uint256 nonce, bytes calldata extra)
        external
        override
        returns (uint256 newTokenId)
    {
        called = true;
        lastLower = newLowerTick;
        lastUpper = newUpperTick;
        lastNonce = nonce;
        lastExtra = extra;
        expectedNonce = nonce + 1;
        return 42;
    }
}

contract RebalanceExecutorTest is Test {
    MockStrategyManager internal strategy;
    RebalanceExecutor internal executor;

    address internal owner = address(0xA11CE);
    address internal callbackProxy = address(0xCA11);
    address internal reactVM = address(0xBEEF);

    bytes32 internal poolId = keccak256("pool");

    function setUp() public {
        vm.startPrank(owner);
        strategy = new MockStrategyManager(poolId);
        executor = new RebalanceExecutor(IStrategyManager(address(strategy)), callbackProxy, owner);
        executor.setReactVMAllowed(reactVM, true);
        vm.stopPrank();
    }

    function testRejectsUnauthorizedCallbackProxy() public {
        vm.expectRevert(abi.encodeWithSelector(RebalanceExecutor.UnauthorizedCallbackProxy.selector, address(this)));
        executor.rebalance(reactVM, poolId, -120, 120, 0, bytes(""));
    }

    function testRejectsUnauthorizedReactVM() public {
        vm.prank(callbackProxy);
        vm.expectRevert(abi.encodeWithSelector(RebalanceExecutor.UnauthorizedReactVM.selector, address(0x1234)));
        executor.rebalance(address(0x1234), poolId, -120, 120, 0, bytes(""));
    }

    function testSkipsReplayNonce() public {
        strategy.setExpectedNonce(3);

        vm.prank(callbackProxy);
        executor.rebalance(reactVM, poolId, -120, 120, 2, bytes(""));

        assertEq(strategy.called(), false);
    }

    function testForwardsValidRebalance() public {
        strategy.setExpectedNonce(0);
        bytes memory extra = abi.encode(uint256(1));

        vm.prank(callbackProxy);
        executor.rebalance(reactVM, poolId, -180, 180, 0, extra);

        assertEq(strategy.called(), true);
        assertEq(strategy.lastLower(), -180);
        assertEq(strategy.lastUpper(), 180);
        assertEq(strategy.lastNonce(), 0);
        assertEq(strategy.lastExtra(), extra);
    }

    function testPoolIdMismatchReverts() public {
        vm.prank(callbackProxy);
        vm.expectRevert(
            abi.encodeWithSelector(RebalanceExecutor.PoolIdMismatch.selector, bytes32(uint256(0xDEAD)), poolId)
        );
        executor.rebalance(reactVM, bytes32(uint256(0xDEAD)), -120, 120, 0, bytes(""));
    }

    function testPauseAndUnpause() public {
        vm.prank(owner);
        executor.pause();

        vm.prank(callbackProxy);
        vm.expectRevert();
        executor.rebalance(reactVM, poolId, -120, 120, 0, bytes(""));

        vm.prank(owner);
        executor.unpause();

        vm.prank(callbackProxy);
        executor.rebalance(reactVM, poolId, -120, 120, 0, bytes(""));
        assertTrue(strategy.called());
    }

    function testSettersOnlyOwner() public {
        vm.prank(address(0x9999));
        vm.expectRevert();
        executor.setCallbackProxy(address(0x1));

        vm.prank(address(0x9999));
        vm.expectRevert();
        executor.setReactVMAllowed(address(0x2), true);

        vm.startPrank(owner);
        executor.setCallbackProxy(address(0x1234));
        executor.setReactVMAllowed(address(0x4567), true);
        vm.stopPrank();

        assertEq(executor.callbackProxy(), address(0x1234));
        assertTrue(executor.allowedReactVM(address(0x4567)));
    }

    function testFuzzNonceForwarding(uint64 expected, uint64 provided) public {
        strategy.setExpectedNonce(expected);

        vm.prank(callbackProxy);
        executor.rebalance(reactVM, poolId, -300, 300, provided, bytes(""));

        if (provided < expected) {
            assertFalse(strategy.called());
            assertEq(strategy.lastNonce(), 0);
        } else {
            assertTrue(strategy.called());
            assertEq(strategy.lastNonce(), provided);
        }
    }
}
