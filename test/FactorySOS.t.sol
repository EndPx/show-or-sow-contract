// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "lib/forge-std/src/Test.sol";
import {FactorySOS} from "../src/FactorySOS.sol";
import {VaultSOS}   from "../src/VaultSOS.sol";
import {USDCMock} from "../src/mocks/USDCMock.sol";

contract FactorySOSTest is Test {

    FactorySOS factory;
    USDCMock         token;

    address owner     = makeAddr("owner");
    address greenFund = makeAddr("greenFund");
    address user      = makeAddr("user");

    uint256 constant STAKE = 100e6;

    function setUp() public {
        token = new USDCMock();

        vm.prank(owner);
        factory = new FactorySOS(greenFund, address(token));
    }

    // ── Constructor ───────────────────────────────────────────────────────────

    function test_InitialState() public view {
        assertEq(factory.greenFund(),     greenFund);
        assertEq(factory.acceptedToken(), address(token));
        assertEq(factory.getVaultCount(), 0);
    }

    function test_RevertIf_ZeroGreenFund() public {
        vm.expectRevert(FactorySOS.InvalidAddress.selector);
        new FactorySOS(address(0), address(token));
    }

    function test_RevertIf_ZeroAcceptedToken() public {
        vm.expectRevert(FactorySOS.InvalidAddress.selector);
        new FactorySOS(greenFund, address(0));
    }

    // ── createVault ───────────────────────────────────────────────────────────

    function test_CreateVault() public {
        vm.prank(user);
        uint256 id = factory.createVault(STAKE, 100);

        assertEq(id, 1);
        assertEq(factory.getVaultCount(), 1);

        address vaultAddr = factory.getVault(1);
        assertTrue(vaultAddr != address(0));
        assertTrue(factory.isValidVault(vaultAddr));

        VaultSOS vault = VaultSOS(vaultAddr);
        assertEq(vault.stakeAmount(),         STAKE);
        assertEq(vault.maxParticipants(),     100);
        assertEq(address(vault.assetToken()), address(token));
        assertEq(vault.greenFund(),           greenFund);
    }

    function test_CreateVault_IdIncrements() public {
        vm.startPrank(user);
        uint256 id1 = factory.createVault(STAKE, 10);
        uint256 id2 = factory.createVault(STAKE, 20);
        vm.stopPrank();
        assertEq(id1, 1);
        assertEq(id2, 2);
        assertEq(factory.getVaultCount(), 2);
    }

    function test_RevertIf_ZeroStakeAmount() public {
        vm.prank(user);
        vm.expectRevert(FactorySOS.InvalidStakeAmount.selector);
        factory.createVault(0, 10);
    }

    function test_RevertIf_ZeroMaxParticipants() public {
        vm.prank(user);
        vm.expectRevert(FactorySOS.InvalidMaxParticipants.selector);
        factory.createVault(STAKE, 0);
    }

    function test_RevertIf_ExceedsMaxParticipantsLimit() public {
        vm.prank(user);
        vm.expectRevert(FactorySOS.InvalidMaxParticipants.selector);
        factory.createVault(STAKE, 10_001);
    }

    // ── Pause ─────────────────────────────────────────────────────────────────

    function test_PausePreventsVaultCreation() public {
        vm.prank(owner);
        factory.pause();

        vm.prank(user);
        vm.expectRevert();
        factory.createVault(STAKE, 10);
    }

    function test_UnpauseResumesVaultCreation() public {
        vm.startPrank(owner);
        factory.pause();
        factory.unpause();
        vm.stopPrank();

        vm.prank(user);
        uint256 id = factory.createVault(STAKE, 10);
        assertEq(id, 1);
    }

    function test_RevertIf_PauseNotOwner() public {
        vm.prank(user);
        vm.expectRevert();
        factory.pause();
    }

    // ── Views ─────────────────────────────────────────────────────────────────

    function test_GetVault_ReturnsZeroForUnknownId() public view {
        assertEq(factory.getVault(999), address(0));
    }

    function test_IsValidVault_ReturnsFalseForRandom() public {
        assertFalse(factory.isValidVault(makeAddr("random")));
    }
}
