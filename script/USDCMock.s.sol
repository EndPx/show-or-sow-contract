// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "lib/forge-std/src/Script.sol";
import {USDCMock} from "../src/mocks/USDCMock.sol";

contract DeployUSDCMock is Script {
    function run() external {
        vm.startBroadcast();

        USDCMock usdc = new USDCMock();

        vm.stopBroadcast();

        console.log("USDCMock deployed:", address(usdc));
        console.log("Decimals         :", usdc.decimals());
    }
}
