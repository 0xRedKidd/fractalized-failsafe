// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/**
 * @title MockUSDC
 * @notice A mock USDC token with 6 decimals for testing purposes.
 */
contract MockUSDC is ERC20 {
    /**
     * @notice Constructor that mints an initial supply to the deployer.
     * @param initialSupply The initial supply in the smallest unit (with 6 decimals).
     */
    constructor(uint256 initialSupply) ERC20("Mock USDC", "mUSDC") {
        _mint(msg.sender, initialSupply);
    }

    /**
     * @notice Overrides the decimals to return 6.
     */
    function decimals() public view virtual override returns (uint8) {
        return 6;
    }
}
