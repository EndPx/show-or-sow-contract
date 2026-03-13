// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {ERC20} from "@openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";

/// @title USDCMock
/// @notice Freely mintable mock USDC for Hedera Testnet and local testing.
/// @dev 6 decimals to match real USDC. Anyone can mint — testnet only.
contract USDCMock is ERC20 {
    constructor() ERC20("USD Coin", "USDC") {}

    function decimals() public pure override returns (uint8) {
        return 6;
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
