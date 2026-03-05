// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

import {IStrategyManager} from "./interfaces/IStrategyManager.sol";

/// @notice Destination-chain callback receiver that authenticates Reactive callbacks and forwards rebalance execution.
contract RebalanceExecutor is Ownable, ReentrancyGuard, Pausable {
    error UnauthorizedCallbackProxy(address caller);
    error UnauthorizedReactVM(address reactVM);
    error PoolIdMismatch(bytes32 provided, bytes32 expected);

    IStrategyManager public immutable strategyManager;
    address public callbackProxy;

    mapping(address => bool) public allowedReactVM;

    event CallbackProxyUpdated(address indexed proxy);
    event ReactVMAllowlistUpdated(address indexed reactVM, bool allowed);
    event RebalanceForwarded(
        address indexed reactVM,
        bytes32 indexed poolId,
        int24 lowerTick,
        int24 upperTick,
        uint256 nonce,
        uint256 strategyExpectedNonce
    );
    event RebalanceSkipped(address indexed reactVM, bytes32 indexed poolId, uint256 nonce, bytes32 reason);

    bytes32 public constant REASON_REPLAY = keccak256("REPLAY_AT_EXECUTOR");

    constructor(IStrategyManager _strategyManager, address _callbackProxy, address initialOwner) Ownable(initialOwner) {
        strategyManager = _strategyManager;
        callbackProxy = _callbackProxy;
    }

    function setCallbackProxy(address newCallbackProxy) external onlyOwner {
        callbackProxy = newCallbackProxy;
        emit CallbackProxyUpdated(newCallbackProxy);
    }

    function setReactVMAllowed(address reactVM, bool allowed) external onlyOwner {
        allowedReactVM[reactVM] = allowed;
        emit ReactVMAllowlistUpdated(reactVM, allowed);
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    /// @notice Callback entrypoint. The first argument is overwritten by Reactive with the actual ReactVM id.
    function rebalance(address reactVM, bytes32 poolId, int24 lowerTick, int24 upperTick, uint256 nonce, bytes calldata extra)
        external
        nonReentrant
        whenNotPaused
    {
        if (msg.sender != callbackProxy) revert UnauthorizedCallbackProxy(msg.sender);
        if (!allowedReactVM[reactVM]) revert UnauthorizedReactVM(reactVM);

        bytes32 expectedPoolId = strategyManager.poolId();
        if (poolId != expectedPoolId) revert PoolIdMismatch(poolId, expectedPoolId);

        uint256 expectedNonce = strategyManager.expectedNonce();
        if (nonce < expectedNonce) {
            emit RebalanceSkipped(reactVM, poolId, nonce, REASON_REPLAY);
            return;
        }

        strategyManager.executeRebalance(lowerTick, upperTick, nonce, extra);

        emit RebalanceForwarded(reactVM, poolId, lowerTick, upperTick, nonce, expectedNonce);
    }
}
