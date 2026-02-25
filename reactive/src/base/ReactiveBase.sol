// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IReactive} from "../interfaces/IReactive.sol";
import {ISystemContract} from "../interfaces/ISystemContract.sol";

abstract contract ReactiveBase is IReactive {
    uint256 internal constant REACTIVE_IGNORE =
        0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;

    ISystemContract internal constant SERVICE_ADDR = ISystemContract(payable(0x0000000000000000000000000000000000fffFfF));

    bool public vm;
    ISystemContract public service;
    uint256 public lastPaidAmount;

    constructor() {
        service = SERVICE_ADDR;
        vm = address(SERVICE_ADDR).code.length == 0;
    }

    function pay(uint256 amount) external virtual override {
        lastPaidAmount = amount;
    }

    receive() external payable virtual override {}
}
