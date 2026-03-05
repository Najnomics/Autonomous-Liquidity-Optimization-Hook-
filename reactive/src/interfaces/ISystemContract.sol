// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IPayable} from "./IPayable.sol";
import {ISubscriptionService} from "./ISubscriptionService.sol";

interface ISystemContract is IPayable, ISubscriptionService {}
