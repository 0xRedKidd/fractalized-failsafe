// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/FractalizedSharesUpgradeable.sol";
import "../src/FractalToken.sol";
import "../src/FractalizedFactory.sol";
import "../src/FractalizedRegistry.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "../src/FractalizedKYC.sol";

/// @notice A test USDC token for simulation.
contract TestToken is ERC20 {
    constructor() ERC20("Test USDC", "tUSDC") {}

    /// @notice Mint tokens for testing.
    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract FractalizedSharesTest is Test {
    FractalizedSharesUpgradeable shares;
    FractalizedFactory factory;
    FractalizedRegistry registry;
    TestToken usdc;
    FractalizedSharesUpgradeable impl;
    FractalizedKYC kyc;

    // Test addresses.
    address investor1 = address(1);
    address investor2 = address(2);
    address initialOwner;

    // Raise parameters:
    uint256 totalRaise = 10000;
    uint256 sharePrice = 100;
    uint256 liquidityPortion = 10;

    function setUp() public {
        initialOwner = address(this);

        // Deploy the test USDC token and mint tokens.
        usdc = new TestToken();
        usdc.mint(initialOwner, 10000);
        usdc.mint(investor1, 10000);
        usdc.mint(investor2, 10000);

        // Deploy KYC and whitelist investors
        kyc = new FractalizedKYC();
        kyc.markKnownUser(investor1);
        kyc.markKnownUser(investor2);

        // Deploy implementation and factory
        impl = new FractalizedSharesUpgradeable();
        factory = new FractalizedFactory(address(impl), address(usdc), address(kyc));
        registry = new FractalizedRegistry();
        registry.registerFactory(address(factory));
        factory.setRegistry(address(registry));

        // Create project
        address sharesAddr = factory.createProject(
            "Test Project",
            "TPROJ",
            totalRaise,
            sharePrice,
            address(0),       // let factory deploy FractalToken
            liquidityPortion
        );
        shares = FractalizedSharesUpgradeable(sharesAddr);
    }

        function testBuySharesAndTransferRestrictions() public {
        // Investor1 buys shares (recorded, but tokens remain with initialOwner)
        vm.startPrank(investor1);
        uint256 buyCount = 10;
        uint256 cost = buyCount * sharePrice;
        usdc.approve(address(shares), cost);
        shares.buyShares(buyCount);
        vm.stopPrank();

        // Verify purchase recorded
        assertEq(shares.raisePurchases(shares.currentRaise(), investor1), buyCount * 1e18);

        // initialOwner transfers tokens to investor1
        uint256 ownerBalBefore = shares.balanceOf(initialOwner);
        uint256 transferAmt = 10;
        shares.transfer(investor1, transferAmt);
        assertEq(shares.balanceOf(investor1), transferAmt, "Investor1 should have received tokens");

        // investor1 cannot transfer tokens to investor2
        vm.prank(investor1);
        vm.expectRevert("Restricted");
        shares.transfer(investor2, 1);

        // investor1 transfers tokens back to initialOwner
        uint256 returnAmt = 3;
        vm.prank(investor1);
        shares.transfer(initialOwner, returnAmt);

        // Verify balances after return
        assertEq(shares.balanceOf(initialOwner), ownerBalBefore + returnAmt - 10, "InitialOwner balance should increase by returnAmt");
        assertEq(shares.balanceOf(investor1), transferAmt - returnAmt, "Investor1 balance should decrease by returnAmt");
    }/*//////////////////////////////////////////////////////////////
                        Transfer Restrictions Tests
    //////////////////////////////////////////////////////////////*/
    function testTransferRestrictions() public {
        // initialOwner has all shares initially
        uint256 ownerBal = shares.balanceOf(address(this));

        // initialOwner can transfer to investor1
        shares.transfer(investor1, 10);
        assertEq(shares.balanceOf(investor1), 10, "Investor1 should receive tokens");

        // investor1 cannot transfer to investor2
        vm.prank(investor1);
        vm.expectRevert("Restricted");
        shares.transfer(investor2, 1);

        // investor1 can transfer back to initialOwner
        vm.prank(investor1);
        shares.transfer(address(this), 5);
        assertEq(shares.balanceOf(address(this)), ownerBal - 10 + 5, "InitialOwner balance incorrect after return");

        // investor1 can transfer back to contract
        vm.prank(investor1);
        shares.transfer(address(shares), 3);
        assertEq(shares.balanceOf(address(shares)), 3, "Contract should receive tokens");
    }
}