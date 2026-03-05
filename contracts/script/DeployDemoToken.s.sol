// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";

import {DemoToken} from "../src/mocks/DemoToken.sol";

contract DeployDemoToken is Script {
    function run() external returns (DemoToken token) {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);

        string memory name = vm.envOr("DEMO_TOKEN_NAME", string("Reactive Demo USD"));
        string memory symbol = vm.envOr("DEMO_TOKEN_SYMBOL", string("rUSD"));
        uint256 supply = vm.envOr("DEMO_TOKEN_INITIAL_SUPPLY", uint256(1_000_000 ether));

        vm.startBroadcast(privateKey);
        token = new DemoToken(name, symbol, deployer, supply);
        vm.stopBroadcast();
    }
}
