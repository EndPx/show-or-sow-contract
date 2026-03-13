// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "lib/forge-std/src/Script.sol";
import {FactorySOS} from "../src/FactorySOS.sol";

contract CreateVault is Script {
    // ── Config — fill these before deploying ─────────────────────────────────
    address constant FACTORY         = 0x0000000000000000000000000000000000000000;
    uint256 constant STAKE_AMOUNT    = 10e6;  // 10 USDC
    uint256 constant MAX_PARTICIPANTS = 100;
    // ─────────────────────────────────────────────────────────────────────────

    function run() external {
        require(FACTORY != address(0), "Set FACTORY address in script");

        FactorySOS factory = FactorySOS(FACTORY);

        vm.startBroadcast();

        uint256 vaultId = factory.createVault(STAKE_AMOUNT, MAX_PARTICIPANTS);

        vm.stopBroadcast();

        address vault = factory.getVault(vaultId);
        console.log("Vault ID        :", vaultId);
        console.log("Vault address   :", vault);
        console.log("Stake amount    :", STAKE_AMOUNT);
        console.log("Max participants:", MAX_PARTICIPANTS);
    }
}
