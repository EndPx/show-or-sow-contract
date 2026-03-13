// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

interface IVaultSOS {

    // ── Enums ─────────────────────────────────────────────────────────────────

    enum Status { NOT_STAKED, STAKED, VERIFIED, CLAIMED }

    // ── Events ────────────────────────────────────────────────────────────────

    event StakingOpened();
    event StakingClosed();
    event EventStarted(uint256 totalStaked);
    event Staked(address indexed participant, uint256 amount);
    event Verified(address indexed participant);
    event Settled(uint256 greenFundFees, uint256 verifiedCount);
    event Claimed(address indexed participant, uint256 amount);

    // ── Errors ────────────────────────────────────────────────────────────────

    error StakingNotOpen();
    error StakingAlreadyOpen();
    error EventAlreadyStarted();
    error VaultNotSettled();
    error VaultAlreadySettled();
    error AlreadyStaked();
    error AlreadyVerified();
    error NotStaked();
    error NotVerified();
    error AlreadyClaimed();
    error NothingToClaim();
    error MaxParticipantsReached();
    error NoParticipants();
    error InvalidAddress();
    error InvalidStakeAmount();
    error InvalidMaxParticipants();
}
