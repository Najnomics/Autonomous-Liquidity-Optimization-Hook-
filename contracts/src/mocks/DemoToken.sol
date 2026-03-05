// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice Simple mintable ERC20 used for Sepolia demo liquidity bootstrapping.
contract DemoToken is ERC20 {
    constructor(string memory name_, string memory symbol_, address initialRecipient, uint256 initialSupply)
        ERC20(name_, symbol_)
    {
        _mint(initialRecipient, initialSupply);
    }

    function mint(address recipient, uint256 amount) external {
        _mint(recipient, amount);
    }
}
