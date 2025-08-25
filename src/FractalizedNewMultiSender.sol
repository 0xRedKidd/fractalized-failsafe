// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract FractalizedNewMultiSender is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public usdc;
    uint256 public constant MAX_BATCH_SIZE = 200;

    event DividendSent(address indexed recipient, address indexed tokenAddress, uint256 amount);
    event DividendInstalled(address indexed tokenAddress, uint256 totalAmount, uint256 timestamp, uint256 installmentId);
    event SharesSent(address indexed recipient, address indexed tokenAddress, uint256 amount);
    event SharesInstalled(address indexed tokenAddress, uint256 totalAmount, uint256 timestamp, uint256 installmentId);
    event Withdrawn(address indexed token, address indexed to, uint256 amount);

    error InvalidToken();
    error InvalidAddress();
    error LengthMismatch();
    error BatchTooLarge();
    error ZeroRecipient();
    error ZeroAmount();
    error NoSupply();
    error BalancesDoNotSumToSupply();

    constructor(address _usdc) Ownable(msg.sender) {
        if (_usdc == address(0)) revert InvalidAddress();
        usdc = IERC20(_usdc);
    }

    function setUSDC(address _usdc) external onlyOwner {
        if (_usdc == address(0)) revert InvalidAddress();
        usdc = IERC20(_usdc);
    }

    /// @notice Pro-rata USDC dividend distribution to holders of `shipTokenAddress`.
    /// @dev Reverts if the sum of provided holder balances != totalSupply() to guarantee full coverage.
    /// @param shipTokenAddress ERC20 whose holders receive the USDC.
    /// @param holders Addresses to read balances from (must cover 100% of supply).
    /// @param totalDividend Total USDC (6 decimals) to distribute.
    /// @param installmentId Unique distribution id.
    function distributeDividendsProRata(
        address shipTokenAddress,
        address[] calldata holders,
        uint256 totalDividend,
        uint256 installmentId
    ) external onlyOwner nonReentrant {
        if (shipTokenAddress == address(0)) revert InvalidToken();
        if (holders.length == 0) revert LengthMismatch();
        if (holders.length > MAX_BATCH_SIZE) revert BatchTooLarge();
        if (totalDividend == 0) revert ZeroAmount();

        IERC20 shipToken = IERC20(shipTokenAddress);

        uint256 supply = shipToken.totalSupply();
        if (supply == 0) revert NoSupply();

        // Validate holders first before any transfers
        uint256 sumBalances;
        for (uint256 i = 0; i < holders.length; ) {
            address h = holders[i];
            if (h == address(0)) revert ZeroRecipient();
            sumBalances += shipToken.balanceOf(h);
            unchecked { ++i; }
        }
        if (sumBalances != supply) revert BalancesDoNotSumToSupply();

        // Pull USDC in once after validation
        usdc.safeTransferFrom(msg.sender, address(this), totalDividend);
        // Pro-rata fan-out; add any rounding dust to the last holder
        uint256 sent;
        for (uint256 i = 0; i < holders.length; ) {
            address h = holders[i];
            uint256 bal = shipToken.balanceOf(h); // re-read to align with distribution block state
            uint256 share = (totalDividend * bal) / supply;

            // last holder receives any remainder to make totals match exactly
            if (i == holders.length - 1) {
                share = totalDividend - sent;
            }

            if (share > 0) {
                usdc.safeTransfer(h, share);
                sent += share;
                emit DividendSent(h, shipTokenAddress, share);
            }

            unchecked { ++i; }
        }

        emit DividendInstalled(shipTokenAddress, totalDividend, block.timestamp, installmentId);
    }

    /// @notice Distributes share tokens to a list of recipients.
    function multiSendShares(
        address tokenAddress,
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 installmentId
    ) external onlyOwner nonReentrant {
        if (tokenAddress == address(0)) revert InvalidToken();
        _validateBatch(recipients, amounts);

        IERC20 token = IERC20(tokenAddress);
        uint256 totalAmount = _sum(amounts);

        token.safeTransferFrom(msg.sender, address(this), totalAmount);

        for (uint256 i = 0; i < recipients.length; ) {
            address to = recipients[i];
            uint256 amt = amounts[i];
            if (to == address(0)) revert ZeroRecipient();
            if (amt == 0) revert ZeroAmount();

            token.safeTransfer(to, amt);
            emit SharesSent(to, tokenAddress, amt);

            unchecked { ++i; }
        }

        emit SharesInstalled(tokenAddress, totalAmount, block.timestamp, installmentId);
    }

    /// @notice Simple USDC multi-send (unchanged).
    function multiSendDividends(
        address tokenAddress,
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 installmentId
    ) external onlyOwner nonReentrant {
        if (tokenAddress == address(0)) revert InvalidToken();
        _validateBatch(recipients, amounts);

        uint256 totalAmount = _sum(amounts);
        usdc.safeTransferFrom(msg.sender, address(this), totalAmount);

        for (uint256 i = 0; i < recipients.length; ) {
            address to = recipients[i];
            uint256 amt = amounts[i];
            if (to == address(0)) revert ZeroRecipient();
            if (amt == 0) revert ZeroAmount();

            usdc.safeTransfer(to, amt);
            emit DividendSent(to, tokenAddress, amt);

            unchecked { ++i; }
        }
        emit DividendInstalled(tokenAddress, totalAmount, block.timestamp, installmentId);
    }

    /// @notice Allows the owner to withdraw tokens from the contract.
    function withdraw(address token, address to, uint256 amount) external onlyOwner nonReentrant {
        if (to == address(0)) revert ZeroRecipient();
        if (amount == 0) revert ZeroAmount();
        IERC20(token).safeTransfer(to, amount);
        emit Withdrawn(token, to, amount);
    }

    // ───────────── internal helpers

    function _validateBatch(address[] calldata recipients, uint256[] calldata amounts) internal pure {
        if (recipients.length != amounts.length) revert LengthMismatch();
        if (recipients.length > MAX_BATCH_SIZE) revert BatchTooLarge();
    }

    function _sum(uint256[] calldata arr) internal pure returns (uint256 total) {
        for (uint256 i = 0; i < arr.length; ) {
            total += arr[i];
            unchecked { ++i; }
        }
    }
}
