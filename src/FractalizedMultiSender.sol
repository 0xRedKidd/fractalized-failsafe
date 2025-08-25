// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract FractalizedMultiSender is Ownable {
    IERC20 public usdc;
    uint256 public constant MAX_BATCH_SIZE = 200;

    // Events for dividend distribution (using USDC)
    event DividendSent(address indexed recipient, address indexed tokenAddress, uint256 amount);
    event DividendInstalled(address indexed tokenAddress, uint256 totalAmount, uint256 timestamp, uint256 installmentId);

    // Events for shares distribution
    event SharesSent(address indexed recipient, address indexed tokenAddress, uint256 amount);
    event SharesInstalled(address indexed tokenAddress, uint256 totalAmount, uint256 timestamp, uint256 installmentId);


    constructor(address _usdc) Ownable(msg.sender) {
        require(_usdc != address(0), "Invalid USDC address");
        usdc = IERC20(_usdc);
    }

    function setUSDC(address _usdc) external onlyOwner {
        require(_usdc != address(0), "Invalid USDC address");
        usdc = IERC20(_usdc);
    }

    /// @notice Distributes USDC dividends to a list of recipients.
    /// @param tokenAddress An arbitrary token address to include in events (can be USDC).
    /// @param recipients The addresses to receive the dividends.
    /// @param amounts The amounts of USDC (with 6 decimals) to send to each recipient.
    /// @param installmentId A unique identifier for this distribution installment.
    function multiSendDividends(
        address tokenAddress,
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 installmentId
    ) external onlyOwner {
        require(tokenAddress != address(0), "Invalid token address");
        require(recipients.length == amounts.length, "Length mismatch");
        require(recipients.length <= MAX_BATCH_SIZE, "Batch size exceeds limit");

        uint256 totalAmount = 0;
        for (uint256 i = 0; i < amounts.length; i++) {
            totalAmount += amounts[i];
        }

        // Transfers USDC from the caller to the contract.
        require(usdc.transferFrom(msg.sender, address(this), totalAmount), "TransferFrom failed");

        // Transfers USDC from the contract to each recipient.
        for (uint256 i = 0; i < recipients.length; i++) {
            require(usdc.transfer(recipients[i], amounts[i]), "Transfer failed");
            emit DividendSent(recipients[i], tokenAddress, amounts[i]);
        }
        emit DividendInstalled(tokenAddress, totalAmount, block.timestamp, installmentId);
    }

    /// @notice Distributes share tokens to a list of recipients.
    /// @param tokenAddress The ERC20 share token contract address.
    /// @param recipients The addresses to receive the share tokens.
    /// @param amounts The amounts of share tokens to send to each recipient.
    /// @param installmentId A unique identifier for this distribution installment.
    function multiSendShares(
        address tokenAddress,
        address[] calldata recipients,
        uint256[] calldata amounts,
        uint256 installmentId
    ) external onlyOwner {
        require(tokenAddress != address(0), "Invalid token address");
        require(recipients.length == amounts.length, "Length mismatch");
        require(recipients.length <= MAX_BATCH_SIZE, "Batch size exceeds limit");

        uint256 totalAmount = 0;
        for (uint256 i = 0; i < amounts.length; i++) {
            totalAmount += amounts[i];
        }

        // Transfers share tokens from the caller to the contract.
        require(IERC20(tokenAddress).transferFrom(msg.sender, address(this), totalAmount), "TransferFrom failed");

        // Transfers share tokens from the contract to each recipient.
        for (uint256 i = 0; i < recipients.length; i++) {
            require(IERC20(tokenAddress).transfer(recipients[i], amounts[i]), "Transfer failed");
            emit SharesSent(recipients[i], tokenAddress, amounts[i]);
        }
        emit SharesInstalled(tokenAddress, totalAmount, block.timestamp, installmentId);
    }

    /// @notice Allows the owner to withdraw tokens from the contract.
    /// @param token The ERC20 token contract address.
    /// @param to The address to receive the tokens.
    /// @param amount The amount of tokens to withdraw.
    function withdraw(address token, address to, uint256 amount) external onlyOwner {
        require(to != address(0), "Invalid recipient");
        require(amount > 0, "Zero amount");
        IERC20(token).transfer(to, amount);
    }
}
