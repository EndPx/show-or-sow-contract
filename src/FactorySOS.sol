// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {VaultSOS} from "./VaultSOS.sol";
import {Ownable} from "@openzeppelin-contracts/contracts/access/Ownable.sol";
import {Pausable} from "@openzeppelin-contracts/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin-contracts/contracts/utils/ReentrancyGuard.sol";

/// @title FactorySOS
/// @notice Deploys VaultSOS instances. All vaults use a single accepted token and greenFund.
contract FactorySOS is Ownable, Pausable, ReentrancyGuard {

    // ── Events ───────────────────────────────────────────────────────────────

    event VaultCreated(
        uint256 indexed vaultId,
        address indexed vault,
        address indexed creator,
        uint256 stakeAmount,
        uint256 maxParticipants,
        uint256 timestamp
    );

    // ── State ────────────────────────────────────────────────────────────────

    uint256 public vaultIdCounter = 1;

    mapping(uint256 => address) public vaults;
    mapping(address => bool)    public isVault;

    /// @notice The only ERC20 token accepted for staking across all vaults.
    address public immutable acceptedToken;

    /// @notice Receives 100% of no-show forfeited stakes.
    address public immutable greenFund;

    // ── Errors ───────────────────────────────────────────────────────────────

    error InvalidAddress();
    error InvalidStakeAmount();
    error InvalidMaxParticipants();

    // ── Constructor ──────────────────────────────────────────────────────────

    constructor(address _greenFund, address _acceptedToken) Ownable(msg.sender) {
        if (_greenFund     == address(0)) revert InvalidAddress();
        if (_acceptedToken == address(0)) revert InvalidAddress();
        greenFund     = _greenFund;
        acceptedToken = _acceptedToken;
    }

    // ── Factory ──────────────────────────────────────────────────────────────

    function createVault(
        uint256 stakeAmount,
        uint256 maxParticipants
    ) external whenNotPaused nonReentrant returns (uint256 vaultId) {
        if (stakeAmount == 0)                                revert InvalidStakeAmount();
        if (maxParticipants == 0 || maxParticipants > 10_000) revert InvalidMaxParticipants();

        vaultId = vaultIdCounter++;

        VaultSOS vault = new VaultSOS(
            vaultId,
            msg.sender,
            address(this),
            acceptedToken,
            stakeAmount,
            maxParticipants,
            greenFund
        );

        vaults[vaultId]         = address(vault);
        isVault[address(vault)] = true;

        emit VaultCreated(
            vaultId,
            address(vault),
            msg.sender,
            stakeAmount,
            maxParticipants,
            block.timestamp
        );
    }

    // ── Admin ────────────────────────────────────────────────────────────────

    function pause()   external onlyOwner { _pause(); }
    function unpause() external onlyOwner { _unpause(); }

    // ── Views ─────────────────────────────────────────────────────────────────

    function getVault(uint256 vaultId)   external view returns (address) { return vaults[vaultId]; }
    function getVaultCount()             external view returns (uint256)  { return vaultIdCounter - 1; }
    function isValidVault(address vault) external view returns (bool)     { return isVault[vault]; }
}
