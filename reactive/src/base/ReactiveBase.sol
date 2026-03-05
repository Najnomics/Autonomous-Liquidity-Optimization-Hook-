// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IReactive} from "../interfaces/IReactive.sol";
import {ISystemContract} from "../interfaces/ISystemContract.sol";

abstract contract ReactiveBase is IReactive {
    uint256 internal constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    error AuthorizedSenderOnly();
    error InsufficientFunds();
    error TransferFailed();

    ISystemContract internal constant SERVICE_ADDR = ISystemContract(payable(0x0000000000000000000000000000000000fffFfF));

    bool public vm;
    ISystemContract public service;
    uint256 public lastPaidAmount;
    mapping(address => bool) internal authorizedSenders;

    constructor() {
        service = SERVICE_ADDR;
        authorizedSenders[address(SERVICE_ADDR)] = true;
        vm = address(SERVICE_ADDR).code.length == 0;
    }

    modifier authorizedSenderOnly() {
        if (!authorizedSenders[msg.sender]) revert AuthorizedSenderOnly();
        _;
    }

    function pay(uint256 amount) external virtual override authorizedSenderOnly {
        _pay(payable(msg.sender), amount);
    }

    function coverDebt() external virtual {
        _pay(payable(address(service)), service.debt(address(this)));
    }

    function _pay(address payable recipient, uint256 amount) internal {
        if (address(this).balance < amount) revert InsufficientFunds();
        if (amount > 0) {
            (bool success,) = recipient.call{value: amount}(new bytes(0));
            if (!success) revert TransferFailed();
        }
        lastPaidAmount = amount;
    }

    receive() external payable virtual override {}
}
