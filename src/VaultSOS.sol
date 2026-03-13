// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {IVaultSOS} from "./interfaces/IVaultSOS.sol";
import {IERC20} from "@openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin-contracts/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin-contracts/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin-contracts/contracts/utils/ReentrancyGuard.sol";

/// @title VaultSOS
/// @notice Show up → get your stake back. No-show → 100% of your stake goes to the Green Fund.
contract VaultSOS is IVaultSOS, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ── Immutables ───────────────────────────────────────────────────────────

    uint256 public immutable vaultId;
    address public immutable factory;
    IERC20  public immutable assetToken;
    uint256 public immutable stakeAmount;
    uint256 public immutable maxParticipants;
    address public immutable greenFund;

    // ── Participant ──────────────────────────────────────────────────────────

    struct Participant {
        bool hasStaked;
        bool isVerified;
        bool hasClaimed;
        uint256 claimableAmount;
    }

    mapping(address => Participant) public participants;
    address[] public participantList;

    // ── State ────────────────────────────────────────────────────────────────

    bool public stakingOpen;
    bool public eventStarted;
    bool public settled;

    uint256 public totalStaked;
    uint256 public verifiedCount;
    uint256 public totalGreenFundFees;

    // ── Constructor ──────────────────────────────────────────────────────────

    constructor(
        uint256 _vaultId,
        address _owner,
        address _factory,
        address _assetToken,
        uint256 _stakeAmount,
        uint256 _maxParticipants,
        address _greenFund
    ) Ownable(_owner) {
        if (_assetToken == address(0)) revert InvalidAddress();
        if (_greenFund  == address(0)) revert InvalidAddress();
        if (_stakeAmount == 0)         revert InvalidStakeAmount();
        if (_maxParticipants == 0)     revert InvalidMaxParticipants();

        vaultId         = _vaultId;
        factory         = _factory;
        assetToken      = IERC20(_assetToken);
        stakeAmount     = _stakeAmount;
        maxParticipants = _maxParticipants;
        greenFund       = _greenFund;
        stakingOpen     = true;

        emit StakingOpened();
    }

    // ── Owner: lifecycle ─────────────────────────────────────────────────────

    function openStaking() external onlyOwner {
        if (eventStarted) revert EventAlreadyStarted();
        if (stakingOpen)  revert StakingAlreadyOpen();
        stakingOpen = true;
        emit StakingOpened();
    }

    function closeStaking() external onlyOwner {
        if (!stakingOpen) revert StakingNotOpen();
        stakingOpen = false;
        emit StakingClosed();
    }

    function startEvent() external onlyOwner {
        if (eventStarted)                revert EventAlreadyStarted();
        if (participantList.length == 0) revert NoParticipants();
        stakingOpen  = false;
        eventStarted = true;
        emit StakingClosed();
        emit EventStarted(totalStaked);
    }

    // ── Owner: verification ──────────────────────────────────────────────────

    function verify(address participant) external onlyOwner {
        _verify(participant);
    }

    function verifyBatch(address[] calldata _participants) external onlyOwner {
        uint256 newlyVerified;
        for (uint256 i; i < _participants.length; ++i) {
            Participant storage p = participants[_participants[i]];
            if (p.hasStaked && !p.isVerified) {
                p.isVerified = true;
                ++newlyVerified;
                emit Verified(_participants[i]);
            }
        }
        verifiedCount += newlyVerified;
    }

    function _verify(address participant) internal {
        Participant storage p = participants[participant];
        if (!p.hasStaked) revert NotStaked();
        if (p.isVerified) revert AlreadyVerified();
        p.isVerified = true;
        ++verifiedCount;
        emit Verified(participant);
    }

    // ── Owner: settle ────────────────────────────────────────────────────────

    function settle() external onlyOwner nonReentrant {
        if (settled)                     revert VaultAlreadySettled();
        if (participantList.length == 0) revert NoParticipants();

        stakingOpen = false;
        settled     = true;

        _distribute();

        emit Settled(totalGreenFundFees, verifiedCount);
    }

    function _distribute() internal {
        uint256 total       = participantList.length;
        uint256 noShowCount = total - verifiedCount;

        uint256 forfeited  = noShowCount * stakeAmount;
        totalGreenFundFees = forfeited;

        for (uint256 i; i < total; ++i) {
            address addr = participantList[i];
            if (participants[addr].isVerified) {
                participants[addr].claimableAmount = stakeAmount;
            }
        }

        if (verifiedCount == 0) {
            totalGreenFundFees = totalStaked;
        }

        if (totalGreenFundFees > 0) {
            assetToken.safeTransfer(greenFund, totalGreenFundFees);
        }
    }

    // ── Participant: stake & claim ────────────────────────────────────────────

    function stake() external nonReentrant {
        if (!stakingOpen)                              revert StakingNotOpen();
        if (eventStarted)                              revert EventAlreadyStarted();
        if (participants[msg.sender].hasStaked)        revert AlreadyStaked();
        if (participantList.length >= maxParticipants) revert MaxParticipantsReached();

        assetToken.safeTransferFrom(msg.sender, address(this), stakeAmount);
        participants[msg.sender].hasStaked = true;
        participantList.push(msg.sender);
        totalStaked += stakeAmount;

        emit Staked(msg.sender, stakeAmount);
    }

    function claim() external nonReentrant {
        Participant storage p = participants[msg.sender];
        if (!settled)               revert VaultNotSettled();
        if (!p.hasStaked)           revert NotStaked();
        if (!p.isVerified)          revert NotVerified();
        if (p.hasClaimed)           revert AlreadyClaimed();
        if (p.claimableAmount == 0) revert NothingToClaim();

        uint256 amount    = p.claimableAmount;
        p.hasClaimed      = true;
        p.claimableAmount = 0;

        assetToken.safeTransfer(msg.sender, amount);
        emit Claimed(msg.sender, amount);
    }

    // ── Views ─────────────────────────────────────────────────────────────────

    function getStatus(address participant) external view returns (Status) {
        Participant storage p = participants[participant];
        if (!p.hasStaked) return Status.NOT_STAKED;
        if (p.hasClaimed) return Status.CLAIMED;
        if (p.isVerified) return Status.VERIFIED;
        return Status.STAKED;
    }

    function getClaimable(address participant) external view returns (uint256) {
        return participants[participant].claimableAmount;
    }

    function getParticipantCount() external view returns (uint256) {
        return participantList.length;
    }

    function getVerifiedCount() external view returns (uint256) {
        return verifiedCount;
    }

    function getVaultInfo()
        external
        view
        returns (
            address _assetToken,
            uint256 _stakeAmount,
            uint256 _maxParticipants,
            uint256 _currentParticipants,
            uint256 _verifiedCount,
            bool    _stakingOpen,
            bool    _eventStarted,
            bool    _settled,
            address _greenFund,
            uint256 _totalGreenFundFees
        )
    {
        return (
            address(assetToken),
            stakeAmount,
            maxParticipants,
            participantList.length,
            verifiedCount,
            stakingOpen,
            eventStarted,
            settled,
            greenFund,
            totalGreenFundFees
        );
    }
}
