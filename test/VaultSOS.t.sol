// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Test} from "lib/forge-std/src/Test.sol";
import {VaultSOS} from "../src/VaultSOS.sol";
import {USDCMock} from "../src/mocks/USDCMock.sol";

// ── Test suite ────────────────────────────────────────────────────────────────
contract VaultSOSTest is Test {

    USDCMock      token;
    VaultSOS vault;

    address owner     = makeAddr("owner");
    address greenFund = makeAddr("greenFund");
    address alice     = makeAddr("alice");
    address bob       = makeAddr("bob");
    address carol     = makeAddr("carol");

    uint256 constant STAKE = 100e6; // 100 USDC (6 decimals)

    function setUp() public {
        token = new USDCMock();

        vm.prank(owner);
        vault = new VaultSOS(
            1,          // vaultId
            owner,      // owner
            address(0), // factory (not relevant for unit tests)
            address(token),
            STAKE,
            50,         // maxParticipants
            greenFund
        );

        // Fund participants
        token.mint(alice, STAKE);
        token.mint(bob,   STAKE);
        token.mint(carol, STAKE);
    }

    // ── Helpers ───────────────────────────────────────────────────────────────

    function _stake(address user) internal {
        vm.startPrank(user);
        token.approve(address(vault), STAKE);
        vault.stake();
        vm.stopPrank();
    }

    // ── Constructor ───────────────────────────────────────────────────────────

    function test_InitialState() public view {
        assertEq(address(vault.assetToken()), address(token));
        assertEq(vault.stakeAmount(), STAKE);
        assertEq(vault.maxParticipants(), 50);
        assertEq(vault.greenFund(), greenFund);
        assertTrue(vault.stakingOpen());
        assertFalse(vault.eventStarted());
        assertFalse(vault.settled());
        assertEq(vault.totalStaked(), 0);
        assertEq(vault.verifiedCount(), 0);
    }

    function test_RevertIf_ZeroGreenFund() public {
        vm.expectRevert(VaultSOS.InvalidAddress.selector);
        new VaultSOS(1, owner, address(0), address(token), STAKE, 10, address(0));
    }

    function test_RevertIf_ZeroStakeAmount() public {
        vm.expectRevert(VaultSOS.InvalidStakeAmount.selector);
        new VaultSOS(1, owner, address(0), address(token), 0, 10, greenFund);
    }

    // ── Staking ───────────────────────────────────────────────────────────────

    function test_Stake() public {
        _stake(alice);
        assertEq(vault.totalStaked(), STAKE);
        assertEq(vault.getParticipantCount(), 1);
        assertEq(uint8(vault.getStatus(alice)), uint8(VaultSOS.Status.STAKED));
    }

    function test_RevertIf_StakeTwice() public {
        _stake(alice);
        vm.startPrank(alice);
        token.approve(address(vault), STAKE);
        vm.expectRevert(VaultSOS.AlreadyStaked.selector);
        vault.stake();
        vm.stopPrank();
    }

    function test_RevertIf_StakeWhenClosed() public {
        vm.prank(owner);
        vault.closeStaking();
        vm.startPrank(alice);
        token.approve(address(vault), STAKE);
        vm.expectRevert(VaultSOS.StakingNotOpen.selector);
        vault.stake();
        vm.stopPrank();
    }

    function test_RevertIf_StakeAfterEventStarted() public {
        _stake(alice);
        vm.prank(owner);
        vault.startEvent();
        vm.startPrank(bob);
        token.approve(address(vault), STAKE);
        vm.expectRevert(VaultSOS.EventAlreadyStarted.selector);
        vault.stake();
        vm.stopPrank();
    }

    function test_RevertIf_ExceedsMaxParticipants() public {
        // Create vault with max=1
        VaultSOS tiny = new VaultSOS(2, owner, address(0), address(token), STAKE, 1, greenFund);
        token.mint(address(this), STAKE * 2);
        token.approve(address(tiny), STAKE * 2);

        tiny.stake();

        token.mint(bob, STAKE);
        vm.startPrank(bob);
        token.approve(address(tiny), STAKE);
        vm.expectRevert(VaultSOS.MaxParticipantsReached.selector);
        tiny.stake();
        vm.stopPrank();
    }

    // ── Owner lifecycle ───────────────────────────────────────────────────────

    function test_StartEvent() public {
        _stake(alice);
        vm.prank(owner);
        vault.startEvent();
        assertTrue(vault.eventStarted());
        assertFalse(vault.stakingOpen());
    }

    function test_RevertIf_StartEventWithNoParticipants() public {
        vm.prank(owner);
        vm.expectRevert(VaultSOS.NoParticipants.selector);
        vault.startEvent();
    }

    function test_RevertIf_StartEventTwice() public {
        _stake(alice);
        vm.startPrank(owner);
        vault.startEvent();
        vm.expectRevert(VaultSOS.EventAlreadyStarted.selector);
        vault.startEvent();
        vm.stopPrank();
    }

    function test_OpenCloseStaking() public {
        vm.startPrank(owner);
        vault.closeStaking();
        assertFalse(vault.stakingOpen());
        vault.openStaking();
        assertTrue(vault.stakingOpen());
        vm.stopPrank();
    }

    // ── Verification ──────────────────────────────────────────────────────────

    function test_VerifySingle() public {
        _stake(alice);
        vm.prank(owner);
        vault.verify(alice);
        assertEq(vault.verifiedCount(), 1);
        assertEq(uint8(vault.getStatus(alice)), uint8(VaultSOS.Status.VERIFIED));
    }

    function test_VerifyBatch() public {
        _stake(alice);
        _stake(bob);
        _stake(carol);
        address[] memory batch = new address[](3);
        batch[0] = alice;
        batch[1] = bob;
        batch[2] = carol;
        vm.prank(owner);
        vault.verifyBatch(batch);
        assertEq(vault.verifiedCount(), 3);
    }

    function test_RevertIf_VerifyUnstaked() public {
        vm.prank(owner);
        vm.expectRevert(VaultSOS.NotStaked.selector);
        vault.verify(alice);
    }

    function test_RevertIf_VerifyTwice() public {
        _stake(alice);
        vm.startPrank(owner);
        vault.verify(alice);
        vm.expectRevert(VaultSOS.AlreadyVerified.selector);
        vault.verify(alice);
        vm.stopPrank();
    }

    // ── Settlement: all show up ───────────────────────────────────────────────

    function test_Settle_AllVerified() public {
        _stake(alice);
        _stake(bob);
        _stake(carol);

        address[] memory batch = new address[](3);
        batch[0] = alice; batch[1] = bob; batch[2] = carol;

        vm.startPrank(owner);
        vault.verifyBatch(batch);
        vault.settle();
        vm.stopPrank();

        // No no-shows → greenFund gets nothing
        assertEq(token.balanceOf(greenFund), 0);
        // Each verified gets their stake back
        assertEq(vault.getClaimable(alice), STAKE);
        assertEq(vault.getClaimable(bob),   STAKE);
        assertEq(vault.getClaimable(carol), STAKE);
    }

    // ── Settlement: partial no-shows ─────────────────────────────────────────

    function test_Settle_OneNoShow() public {
        _stake(alice);
        _stake(bob);   // bob will no-show
        _stake(carol);

        vm.startPrank(owner);
        vault.verify(alice);
        vault.verify(carol);
        vault.settle();
        vm.stopPrank();

        // Bob forfeits 100% of stake to greenFund
        assertEq(token.balanceOf(greenFund), STAKE);
        // Alice and Carol each get their stake back only
        assertEq(vault.getClaimable(alice), STAKE);
        assertEq(vault.getClaimable(carol), STAKE);
        assertEq(vault.getClaimable(bob),   0);
    }

    function test_Settle_AllNoShow() public {
        _stake(alice);
        _stake(bob);

        // nobody verified
        vm.prank(owner);
        vault.settle();

        // all stakes go to greenFund
        assertEq(token.balanceOf(greenFund), STAKE * 2);
        assertEq(vault.totalGreenFundFees(), STAKE * 2);
    }

    function test_RevertIf_SettleTwice() public {
        _stake(alice);
        vm.startPrank(owner);
        vault.verify(alice);
        vault.settle();
        vm.expectRevert(VaultSOS.VaultAlreadySettled.selector);
        vault.settle();
        vm.stopPrank();
    }

    function test_RevertIf_SettleNoParticipants() public {
        vm.prank(owner);
        vm.expectRevert(VaultSOS.NoParticipants.selector);
        vault.settle();
    }

    // ── Claim ─────────────────────────────────────────────────────────────────

    function test_Claim() public {
        _stake(alice);
        vm.startPrank(owner);
        vault.verify(alice);
        vault.settle();
        vm.stopPrank();

        uint256 balBefore = token.balanceOf(alice);
        vm.prank(alice);
        vault.claim();
        assertEq(token.balanceOf(alice), balBefore + STAKE);
        assertEq(uint8(vault.getStatus(alice)), uint8(VaultSOS.Status.CLAIMED));
    }

    function test_RevertIf_ClaimBeforeSettle() public {
        _stake(alice);
        vm.prank(owner);
        vault.verify(alice);
        vm.prank(alice);
        vm.expectRevert(VaultSOS.VaultNotSettled.selector);
        vault.claim();
    }

    function test_RevertIf_ClaimUnverified() public {
        _stake(alice);
        _stake(bob);
        vm.startPrank(owner);
        vault.verify(alice);
        vault.settle();
        vm.stopPrank();
        vm.prank(bob);
        vm.expectRevert(VaultSOS.NotVerified.selector);
        vault.claim();
    }

    function test_RevertIf_ClaimTwice() public {
        _stake(alice);
        vm.startPrank(owner);
        vault.verify(alice);
        vault.settle();
        vm.stopPrank();
        vm.startPrank(alice);
        vault.claim();
        vm.expectRevert(VaultSOS.AlreadyClaimed.selector);
        vault.claim();
        vm.stopPrank();
    }

    // ── Vault balance consistency ─────────────────────────────────────────────

    function test_VaultBalanceAfterFullCycle() public {
        _stake(alice);
        _stake(bob);   // no-show
        _stake(carol);

        vm.startPrank(owner);
        vault.verify(alice);
        vault.verify(carol);
        vault.settle();
        vm.stopPrank();

        vm.prank(alice);
        vault.claim();
        vm.prank(carol);
        vault.claim();

        // Vault should be drained (bob's stake went to greenFund at settle)
        assertEq(token.balanceOf(address(vault)), 0);
        assertEq(token.balanceOf(greenFund), STAKE);
    }

    // ── Views ─────────────────────────────────────────────────────────────────

    function test_GetVaultInfo() public view {
        (
            address _asset,
            uint256 _stakeAmount,
            uint256 _maxP,
            uint256 _currentP,
            uint256 _verified,
            bool _open,
            bool _started,
            bool _settled,
            address _gf,
            uint256 _fees
        ) = vault.getVaultInfo();

        assertEq(_asset,      address(token));
        assertEq(_stakeAmount, STAKE);
        assertEq(_maxP,       50);
        assertEq(_currentP,   0);
        assertEq(_verified,   0);
        assertTrue(_open);
        assertFalse(_started);
        assertFalse(_settled);
        assertEq(_gf,         greenFund);
        assertEq(_fees,       0);
    }
}
