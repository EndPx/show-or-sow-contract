// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "lib/forge-std/src/Script.sol";
import {FactorySOS} from "../src/FactorySOS.sol";
import {USDCMock} from "../src/mocks/USDCMock.sol";

contract DeployFactory is Script {
    // ── Config — fill these before deploying ─────────────────────────────────
    address constant GREEN_FUND = 0x0000000000000000000000000000000000000000;

    // Set to address(0) to auto-deploy a fresh USDCMock
    address constant USDC_MOCK = address(0);
    // ─────────────────────────────────────────────────────────────────────────

    function run() external {
        require(GREEN_FUND != address(0), "Set GREEN_FUND address in script");

        vm.startBroadcast();

        address tokenAddr = USDC_MOCK;
        if (tokenAddr == address(0)) {
            USDCMock usdc = new USDCMock();
            tokenAddr = address(usdc);
            console.log("USDCMock deployed:", tokenAddr);
        }

        FactorySOS factory = new FactorySOS(GREEN_FUND, tokenAddr);

        vm.stopBroadcast();

        console.log("FactorySOS :", address(factory));
        console.log("Green Fund       :", GREEN_FUND);
        console.log("Accepted token   :", tokenAddr);
    }
}
