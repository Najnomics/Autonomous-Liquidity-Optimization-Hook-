// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IStrategyManager {
    function poolId() external view returns (bytes32);
    function expectedNonce() external view returns (uint256);

    function executeRebalance(int24 newLowerTick, int24 newUpperTick, uint256 nonce, bytes calldata extra)
        external
        returns (uint256 newTokenId);
}
