pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/FractalizedSharesUpgradeable.sol";
import "../src/FractalToken.sol";
import "../src/FractalizedFactory.sol";
import "../src/FractalizedRegistry.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "../src/FractalizedKYC.sol";

contract TestToken is ERC20 {
    constructor() ERC20("Test USDC", "tUSDC") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}

contract BurnAndRegisterTest is Test {
    FractalizedSharesUpgradeable shares;
    FractalizedFactory factory;
    FractalizedRegistry registry;
    TestToken usdc;
    FractalizedSharesUpgradeable impl;
    FractalizedKYC kyc;

    address owner;
    address investor1 = address(1);
    address investor2 = address(2);
    address investor3 = address(3);

    uint256 totalRaise = 10000;
    uint256 sharePrice = 100;
    uint256 liquidityPortion = 10;

    function setUp() public {
        owner = address(this);

        usdc = new TestToken();
        usdc.mint(owner, 100000);
        usdc.mint(investor1, 10000);
        usdc.mint(investor2, 10000);
        usdc.mint(investor3, 10000);

        kyc = new FractalizedKYC();
        kyc.markKnownUser(investor1);
        kyc.markKnownUser(investor2);
        kyc.markKnownUser(investor3);

        impl = new FractalizedSharesUpgradeable();
        factory = new FractalizedFactory(address(impl), address(usdc), address(kyc));
        registry = new FractalizedRegistry();
        registry.registerFactory(address(factory));
        factory.setRegistry(address(registry));

        address sharesAddr = factory.createProject(
            "Test Project",
            "TPROJ",
            totalRaise,
            sharePrice,
            address(0),
            liquidityPortion
        );
        shares = FractalizedSharesUpgradeable(sharesAddr);
    }

    function testRegisterInvestors() public {
        address[] memory investors = new address[](3);
        uint256[] memory shareAmounts = new uint256[](3);
        
        investors[0] = investor1;
        investors[1] = investor2;
        investors[2] = investor3;
        
        shareAmounts[0] = 10;
        shareAmounts[1] = 20;
        shareAmounts[2] = 15;

        uint256 totalSharesRegistered = 45;
        
        shares.registerInvestors(investors, shareAmounts);

        assertEq(shares.raisePurchases(shares.currentRaise(), investor1), 10 * 1e18);
        assertEq(shares.raisePurchases(shares.currentRaise(), investor2), 20 * 1e18);
        assertEq(shares.raisePurchases(shares.currentRaise(), investor3), 15 * 1e18);
        assertEq(shares.currentRaiseSold(), totalSharesRegistered * 1e18);
    }

    function testRegisterInvestorsFailsWithMismatchedArrays() public {
        address[] memory investors = new address[](2);
        uint256[] memory shareAmounts = new uint256[](3);
        
        investors[0] = investor1;
        investors[1] = investor2;
        
        shareAmounts[0] = 10;
        shareAmounts[1] = 20;
        shareAmounts[2] = 15;

        vm.expectRevert("Mismatched arrays");
        shares.registerInvestors(investors, shareAmounts);
    }

    function testRegisterInvestorsFailsWhenRaiseInactive() public {
        shares.closeRaise();
        
        address[] memory investors = new address[](1);
        uint256[] memory shareAmounts = new uint256[](1);
        
        investors[0] = investor1;
        shareAmounts[0] = 10;

        vm.expectRevert("Raise is not active");
        shares.registerInvestors(investors, shareAmounts);
    }

    function testRegisterInvestorsFailsWithNonKYCUser() public {
        address nonKYCUser = address(99);
        
        address[] memory investors = new address[](1);
        uint256[] memory shareAmounts = new uint256[](1);
        
        investors[0] = nonKYCUser;
        shareAmounts[0] = 10;

        vm.expectRevert("Not KYC approved");
        shares.registerInvestors(investors, shareAmounts);
    }

    function testBurnTokens() public {
        uint256 initialSupply = shares.totalSupply();
        uint256 burnAmount = 50 * 1e18;
        
        shares.burn(burnAmount);
        
        assertEq(shares.totalSupply(), initialSupply - burnAmount);
        assertEq(shares.balanceOf(owner), initialSupply - burnAmount);
    }

    function testBurnFromWithAllowance() public {
        uint256 burnAmount = 30 * 1e18;
        
        shares.transfer(investor1, burnAmount);
        
        vm.prank(investor1);
        shares.approve(owner, burnAmount);
        
        uint256 initialSupply = shares.totalSupply();
        uint256 initialBalance = shares.balanceOf(investor1);
        
        shares.burnFrom(investor1, burnAmount);
        
        assertEq(shares.totalSupply(), initialSupply - burnAmount);
        assertEq(shares.balanceOf(investor1), initialBalance - burnAmount);
        assertEq(shares.allowance(investor1, owner), 0);
    }

    function testBurnFromFailsWithoutAllowance() public {
        uint256 burnAmount = 20 * 1e18;
        
        shares.transfer(investor1, burnAmount);
        
        vm.expectRevert();
        shares.burnFrom(investor1, burnAmount);
    }

    function testBurnFailsWithInsufficientBalance() public {
        uint256 totalSupply = shares.totalSupply();
        uint256 burnAmount = totalSupply + 1;
        
        vm.expectRevert();
        shares.burn(burnAmount);
    }

    function testRegisterInvestorsExceedsAvailableShares() public {
        uint256 maxShares = shares.maxShares();
        uint256 liquidityShares = shares.liquidityShares();
        uint256 availableShares = maxShares - liquidityShares;
        
        address[] memory investors = new address[](1);
        uint256[] memory shareAmounts = new uint256[](1);
        
        investors[0] = investor1;
        shareAmounts[0] = availableShares + 1;

        vm.expectRevert("Purchase exceeds available investor shares");
        shares.registerInvestors(investors, shareAmounts);
    }
}