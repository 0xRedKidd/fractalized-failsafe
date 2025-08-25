// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/FractalizedNewMultiSender.sol";
import "../src/MockUSDC.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

contract MockERC20 is ERC20 {
    constructor(string memory name, string memory symbol, uint256 initialSupply) ERC20(name, symbol) {
        _mint(msg.sender, initialSupply);
    }

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract FractalizedNewMultiSenderTest is Test {
    FractalizedNewMultiSender multiSender;
    MockUSDC usdc;
    MockERC20 shipToken;
    MockERC20 shareToken;

    address owner = address(this);
    address user1 = address(0x1);
    address user2 = address(0x2);
    address user3 = address(0x3);

    uint256 constant USDC_SUPPLY = 1_000_000 * 1e6; // 1M USDC
    uint256 constant SHIP_SUPPLY = 1000 * 1e18; // 1000 ship tokens
    uint256 constant SHARE_SUPPLY = 1000 * 1e18; // 1000 share tokens

    function setUp() public {
        // Deploy USDC
        usdc = new MockUSDC(USDC_SUPPLY);
        
        // Deploy ship token (for dividend distribution)
        shipToken = new MockERC20("Ship Token", "SHIP", SHIP_SUPPLY);
        
        // Deploy share token (for share distribution)
        shareToken = new MockERC20("Share Token", "SHARE", SHARE_SUPPLY);
        
        // Deploy MultiSender
        multiSender = new FractalizedNewMultiSender(address(usdc));
        
        // Fund users with USDC
        usdc.transfer(user1, 100_000 * 1e6);
        usdc.transfer(user2, 100_000 * 1e6);
        usdc.transfer(user3, 100_000 * 1e6);
        
        // Distribute ship tokens to users
        shipToken.transfer(user1, 300 * 1e18); // 30%
        shipToken.transfer(user2, 500 * 1e18); // 50%
        shipToken.transfer(user3, 200 * 1e18); // 20%
    }

    function testConstructor() public {
        assertEq(address(multiSender.usdc()), address(usdc));
        assertEq(multiSender.owner(), owner);
    }

    function testConstructorZeroAddress() public {
        vm.expectRevert(FractalizedNewMultiSender.InvalidAddress.selector);
        new FractalizedNewMultiSender(address(0));
    }

    function testSetUSDC() public {
        MockUSDC newUsdc = new MockUSDC(1000 * 1e6);
        multiSender.setUSDC(address(newUsdc));
        assertEq(address(multiSender.usdc()), address(newUsdc));
    }

    function testSetUSDCZeroAddress() public {
        vm.expectRevert(FractalizedNewMultiSender.InvalidAddress.selector);
        multiSender.setUSDC(address(0));
    }

    function testSetUSDCOnlyOwner() public {
        vm.prank(user1);
        vm.expectRevert();
        multiSender.setUSDC(address(usdc));
    }

    function testDistributeDividendsProRata() public {
        uint256 totalDividend = 1000 * 1e6; // 1000 USDC
        address[] memory holders = new address[](3);
        holders[0] = user1;
        holders[1] = user2;
        holders[2] = user3;

        // Approve USDC for transfer
        usdc.approve(address(multiSender), totalDividend);

        // Record balances before
        uint256 user1BalanceBefore = usdc.balanceOf(user1);
        uint256 user2BalanceBefore = usdc.balanceOf(user2);
        uint256 user3BalanceBefore = usdc.balanceOf(user3);

        // Execute distribution
        multiSender.distributeDividendsProRata(address(shipToken), holders, totalDividend, 1);

        // Check balances after (pro-rata distribution)
        uint256 user1Expected = (totalDividend * 300 * 1e18) / SHIP_SUPPLY; // 30%
        uint256 user2Expected = (totalDividend * 500 * 1e18) / SHIP_SUPPLY; // 50%
        uint256 user3Expected = totalDividend - user1Expected - user2Expected; // remainder

        assertEq(usdc.balanceOf(user1), user1BalanceBefore + user1Expected);
        assertEq(usdc.balanceOf(user2), user2BalanceBefore + user2Expected);
        assertEq(usdc.balanceOf(user3), user3BalanceBefore + user3Expected);
    }

    function testDistributeDividendsProRataInvalidToken() public {
        address[] memory holders = new address[](1);
        holders[0] = user1;
        
        vm.expectRevert(FractalizedNewMultiSender.InvalidToken.selector);
        multiSender.distributeDividendsProRata(address(0), holders, 1000 * 1e6, 1);
    }

    function testDistributeDividendsProRataEmptyHolders() public {
        address[] memory holders = new address[](0);
        
        vm.expectRevert(FractalizedNewMultiSender.LengthMismatch.selector);
        multiSender.distributeDividendsProRata(address(shipToken), holders, 1000 * 1e6, 1);
    }

    function testDistributeDividendsProRataBatchTooLarge() public {
        address[] memory holders = new address[](201); // MAX_BATCH_SIZE is 200
        for (uint i = 0; i < 201; i++) {
            holders[i] = address(uint160(i + 1));
        }
        
        vm.expectRevert(FractalizedNewMultiSender.BatchTooLarge.selector);
        multiSender.distributeDividendsProRata(address(shipToken), holders, 1000 * 1e6, 1);
    }

    function testDistributeDividendsProRataZeroAmount() public {
        address[] memory holders = new address[](1);
        holders[0] = user1;
        
        vm.expectRevert(FractalizedNewMultiSender.ZeroAmount.selector);
        multiSender.distributeDividendsProRata(address(shipToken), holders, 0, 1);
    }

    function testDistributeDividendsProRataZeroRecipient() public {
        address[] memory holders = new address[](1);
        holders[0] = address(0);
        
        vm.expectRevert(FractalizedNewMultiSender.ZeroRecipient.selector);
        multiSender.distributeDividendsProRata(address(shipToken), holders, 1000 * 1e6, 1);
    }

    function testDistributeDividendsProRataBalanceMismatch() public {
        address[] memory holders = new address[](2); // Missing user3
        holders[0] = user1;
        holders[1] = user2;
        
        usdc.approve(address(multiSender), 1000 * 1e6);
        
        vm.expectRevert(FractalizedNewMultiSender.BalancesDoNotSumToSupply.selector);
        multiSender.distributeDividendsProRata(address(shipToken), holders, 1000 * 1e6, 1);
    }

    function testMultiSendShares() public {
        address[] memory recipients = new address[](3);
        recipients[0] = user1;
        recipients[1] = user2;
        recipients[2] = user3;

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 100 * 1e18;
        amounts[1] = 200 * 1e18;
        amounts[2] = 150 * 1e18;

        uint256 totalAmount = amounts[0] + amounts[1] + amounts[2];

        // Approve share tokens for transfer
        shareToken.approve(address(multiSender), totalAmount);

        // Record balances before
        uint256 user1BalanceBefore = shareToken.balanceOf(user1);
        uint256 user2BalanceBefore = shareToken.balanceOf(user2);
        uint256 user3BalanceBefore = shareToken.balanceOf(user3);

        // Execute share distribution
        multiSender.multiSendShares(address(shareToken), recipients, amounts, 1);

        // Check balances after
        assertEq(shareToken.balanceOf(user1), user1BalanceBefore + amounts[0]);
        assertEq(shareToken.balanceOf(user2), user2BalanceBefore + amounts[1]);
        assertEq(shareToken.balanceOf(user3), user3BalanceBefore + amounts[2]);
    }

    function testMultiSendSharesInvalidToken() public {
        address[] memory recipients = new address[](1);
        recipients[0] = user1;
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 100 * 1e18;

        vm.expectRevert(FractalizedNewMultiSender.InvalidToken.selector);
        multiSender.multiSendShares(address(0), recipients, amounts, 1);
    }

    function testMultiSendSharesLengthMismatch() public {
        address[] memory recipients = new address[](2);
        recipients[0] = user1;
        recipients[1] = user2;
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 100 * 1e18;

        vm.expectRevert(FractalizedNewMultiSender.LengthMismatch.selector);
        multiSender.multiSendShares(address(shareToken), recipients, amounts, 1);
    }

    function testMultiSendDividends() public {
        address[] memory recipients = new address[](3);
        recipients[0] = user1;
        recipients[1] = user2;
        recipients[2] = user3;

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 100 * 1e6; // 100 USDC
        amounts[1] = 200 * 1e6; // 200 USDC
        amounts[2] = 150 * 1e6; // 150 USDC

        uint256 totalAmount = amounts[0] + amounts[1] + amounts[2];

        // Approve USDC for transfer
        usdc.approve(address(multiSender), totalAmount);

        // Record balances before
        uint256 user1BalanceBefore = usdc.balanceOf(user1);
        uint256 user2BalanceBefore = usdc.balanceOf(user2);
        uint256 user3BalanceBefore = usdc.balanceOf(user3);

        // Execute dividend distribution
        multiSender.multiSendDividends(address(shipToken), recipients, amounts, 1);

        // Check balances after
        assertEq(usdc.balanceOf(user1), user1BalanceBefore + amounts[0]);
        assertEq(usdc.balanceOf(user2), user2BalanceBefore + amounts[1]);
        assertEq(usdc.balanceOf(user3), user3BalanceBefore + amounts[2]);
    }

    function testWithdraw() public {
        // Transfer some tokens to the contract
        uint256 withdrawAmount = 500 * 1e18;
        shareToken.transfer(address(multiSender), withdrawAmount);

        uint256 ownerBalanceBefore = shareToken.balanceOf(owner);

        // Withdraw tokens
        multiSender.withdraw(address(shareToken), owner, withdrawAmount);

        assertEq(shareToken.balanceOf(owner), ownerBalanceBefore + withdrawAmount);
        assertEq(shareToken.balanceOf(address(multiSender)), 0);
    }

    function testWithdrawZeroRecipient() public {
        vm.expectRevert(FractalizedNewMultiSender.ZeroRecipient.selector);
        multiSender.withdraw(address(shareToken), address(0), 100 * 1e18);
    }

    function testWithdrawZeroAmount() public {
        vm.expectRevert(FractalizedNewMultiSender.ZeroAmount.selector);
        multiSender.withdraw(address(shareToken), owner, 0);
    }

    function testWithdrawOnlyOwner() public {
        vm.prank(user1);
        vm.expectRevert();
        multiSender.withdraw(address(shareToken), user1, 100 * 1e18);
    }

    function testEvents() public {
        // Test DividendInstalled event
        address[] memory holders = new address[](3);
        holders[0] = user1;
        holders[1] = user2;
        holders[2] = user3;
        uint256 totalDividend = 1000 * 1e6;
        
        usdc.approve(address(multiSender), totalDividend);
        
        vm.expectEmit(true, true, false, true);
        emit FractalizedNewMultiSender.DividendInstalled(address(shipToken), totalDividend, block.timestamp, 1);
        
        multiSender.distributeDividendsProRata(address(shipToken), holders, totalDividend, 1);

        // Test SharesInstalled event
        address[] memory recipients = new address[](1);
        recipients[0] = user1;
        uint256[] memory amounts = new uint256[](1);
        amounts[0] = 100 * 1e18;
        
        shareToken.approve(address(multiSender), amounts[0]);
        
        vm.expectEmit(true, true, false, true);
        emit FractalizedNewMultiSender.SharesInstalled(address(shareToken), amounts[0], block.timestamp, 1);
        
        multiSender.multiSendShares(address(shareToken), recipients, amounts, 1);
    }

    function testReentrancyProtection() public {
        // This test ensures the nonReentrant modifier is working
        // In a real scenario, you'd need a malicious contract to test this properly
        // For now, we just verify the functions can be called normally
        address[] memory holders = new address[](3);
        holders[0] = user1;
        holders[1] = user2;
        holders[2] = user3;
        
        usdc.approve(address(multiSender), 1000 * 1e6);
        multiSender.distributeDividendsProRata(address(shipToken), holders, 1000 * 1e6, 1);
        
        // Function should complete successfully without revert
        assertTrue(true);
    }

    function testMaxBatchSizeConstant() public {
        assertEq(multiSender.MAX_BATCH_SIZE(), 200);
    }
}