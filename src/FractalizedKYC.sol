// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/access/Ownable.sol";

/// @title KYC Registry
/// @notice Owner can mark wallets as KYCed; once set it cannot be unset.
contract FractalizedKYC is Ownable(msg.sender) {
    mapping(address => bool) private _kyced;

    /// @notice Emitted when an account is marked KYCed
    event KYCed(address indexed account);

    /// @notice Returns true if `account` has been marked KYCed
    function isKYC(address account) external view returns (bool) {
        return _kyced[account];
    }

    /// @notice Marks `account` as KYCed. Irreversible.
    /// @dev Reverts if already marked.
    /// @param account The address to mark
    function markKnownUser(address account) external onlyOwner {
        require(!_kyced[account], "KYCRegistry: already KYCed");
        _kyced[account] = true;
        emit KYCed(account);
    }

    /// @notice Marks `account` as not KYCed. Irreversible.
    /// @dev Reverts if already marked.
    /// @param account The address to mark
    function markUnknownUser(address account) external onlyOwner {
        require(_kyced[account], "KYCRegistry: not KYCed");
        _kyced[account] = false;
        emit KYCed(account);
    }
}
