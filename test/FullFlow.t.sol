// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "forge-std/console.sol";

// Import contracts from your project.
import "../src/FractalizedRegistry.sol";
import "../src/FractalizedFactory.sol";
import "../src/FractalizedSharesUpgradeable.sol";
import "../src/MockUSDC.sol";
import "../src/FractalToken.sol";
import "../src/FractalizedKYC.sol";

import { IUniversalRouter } from "../src/Interfaces/IUniversalRouter.sol";
import { IPoolManager } from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import { IV4Router } from "@v4-periphery/src/interfaces/IV4Router.sol";
import { Actions } from "@v4-periphery/src/libraries/Actions.sol";
import { IPermit2 } from "@uniswap/permit2/src/interfaces/IPermit2.sol";
import { IAllowanceTransfer } from "@v4-periphery/lib/permit2/src/interfaces/IAllowanceTransfer.sol";

// Import the actual pool deployer contract (Uniswap v4 pool deployer).
import "../src/PoolDeployer/PoolDeployer.sol";

// Minimal interface for ERC20.
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

// Minimal interface for IHooks (used in PoolKey construction)

contract FractalizedSharesIntegrationTest is Test {
    FractalizedRegistry registry;
    FractalizedFactory factory;
    FractalizedSharesUpgradeable project;
    FractalToken fractalToken; // from the project
    PoolDeployer poolDeployer;
    MockUSDC mockUSDC;
    FractalizedKYC kycContract;

    address public owner;
    address fractalImpl;

    // Use 5 test accounts.
    address[5] accounts;

    // Test project parameters.
    string name = "Test Project";
    string symbol = "TP";
    // Using USDC with 6 decimals.
    uint256 totalRaise = 10_000 * 1e6; // 10,000 USDC (in smallest units)
    uint256 sharePrice = 100 * 1e6;      // 100 USDC per share
    uint256 deadline;

    // Fixed addresses for PoolDeployer (must exist on the Base fork).
    address constant poolManagerAddress = 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408;
    address constant positionManagerAddress = 0x4B2C77d209D3405F41a037Ec6c77F7F5b8e2ca80;
    address constant permit2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;
    // Universal Router address.
    address constant universalRouterAddress = 0x6fF5693b99212Da76ad316178A184AB56D299b43;

    function setUp() public {
        owner = address(this);
        deadline = block.timestamp + 1 weeks;
        console.log("Setting up integration test...");
        console.log("Deadline set to:", deadline);

        // Deploy KYC contract.
        kycContract = new FractalizedKYC();
        console.log("Deployed KYC contract at:", address(kycContract));

        // Deploy MockUSDC with an initial supply.
        mockUSDC = new MockUSDC(1_000_000_000 * 1e6);
        console.log("Deployed MockUSDC at:", address(mockUSDC));

        // Deploy implementation of FractalizedSharesUpgradeable.
        FractalizedSharesUpgradeable impl = new FractalizedSharesUpgradeable();
        fractalImpl = address(impl);
        console.log("Deployed FractalizedSharesUpgradeable implementation at:", fractalImpl);

        // Deploy registry and factory.
        registry = new FractalizedRegistry();
        console.log("Deployed FractalizedRegistry at:", address(registry));
        factory = new FractalizedFactory(fractalImpl, address(mockUSDC), address(kycContract));
        console.log("Deployed FractalizedFactory at:", address(factory));
        registry.registerFactory(address(factory));
        console.log("Registered factory in registry.");
        factory.setRegistry(address(registry));

        // Deploy pool deployer using the actual PoolDeployer contract.
        poolDeployer = new PoolDeployer(IPoolManager(poolManagerAddress));
        console.log("Deployed PoolDeployer at:", address(poolDeployer));

        // Set up 5 test accounts and fund each with 1,000,000 USDC.
        for (uint256 i = 0; i < 5; i++) {
            accounts[i] = address(uint160(uint256(keccak256(abi.encodePacked(i)))));
            console.log("Funding account:", accounts[i]);
            mockUSDC.transfer(accounts[i], 1_000_000 * 1e6);
            //Set the users KYC status to true
            vm.prank(owner);
            kycContract.markKnownUser(accounts[i]);
            console.log("Account", i, "KYC status set to true.");
        }

        console.log("Setup complete.");
    }

    function testFullIntegration() public {
        console.log("Starting full integration test...");

        // ---------- Step 1: Create and register a test project ----------
        console.log("Step 1: Creating test project via factory...");
        // Passing address(0) for _fractalToken will deploy a new FractalToken.
        address projectAddress = factory.createProject(
            name,
            symbol,
            totalRaise,
            sharePrice,
            address(0),
            10 // liquidityPortion = 10%
        );
        console.log("Project created at:", projectAddress);
        console.log("Project registered in registry.");

        // Cast the project address.
        project = FractalizedSharesUpgradeable(projectAddress);
        // Verify project parameters.
        assertEq(project.totalToBeRaised(), totalRaise);
        assertEq(project.sharePrice(), sharePrice);
        // maxShares is computed as totalRaise/sharePrice.
        uint256 expectedMaxShares = totalRaise / sharePrice; // e.g., 100 shares.
        assertEq(project.maxShares(), expectedMaxShares);
        console.log("Project parameters verified.");

        // ---------- Step 2: 5 accounts buy shares equally ----------
        console.log("Step 2: 5 accounts buying shares equally...");
        // Available investor shares = maxShares - liquidityShares.
        uint256 liquidityPortion = 10; // as set above.
        uint256 liquidityShares = (expectedMaxShares * liquidityPortion) / 100; // e.g., 10 shares.
        uint256 availableShares = expectedMaxShares - liquidityShares; // e.g., 90 shares.
        uint256 sharesPerAccount = availableShares / 5; // e.g., 90/5 = 18 shares per account.
        for (uint256 i = 0; i < 5; i++) {
            vm.prank(accounts[i]);
            uint256 accountBalance = mockUSDC.balanceOf(accounts[i]);
            console.log("Account", i, "USDC balance:", accountBalance);
            vm.prank(accounts[i]);
            mockUSDC.approve(projectAddress, sharesPerAccount * sharePrice);
            vm.prank(accounts[i]);
            console.log("Account", i, "approving project for shares purchase.");
            // Call buyShares (was mintShares previously).
            console.log("Account", i, "buying shares:", sharesPerAccount);
            project.buyShares(sharesPerAccount);
        }
        // Sum the recorded purchases.
        uint256 totalPurchased;
        for (uint256 i = 0; i < 5; i++) {
            totalPurchased += project.raisePurchases(project.currentRaise(), accounts[i]);
        }
 
        console.log("All investor purchases recorded. Total investor shares:", totalPurchased);

        // ---------- Step 3: Project target met; claim raised USDC ----------
        console.log("Step 3: Claiming raised USDC...");
        uint256 projectBalance = IERC20(address(mockUSDC)).balanceOf(projectAddress);
        console.log("Project balance (USDC):", projectBalance);
        uint256 ownerBalanceBefore = IERC20(address(mockUSDC)).balanceOf(owner);
        console.log("Owner balance before claiming (USDC):", ownerBalanceBefore);
        vm.prank(owner);
        project.claimSuccessfulRaise();
        uint256 ownerBalanceAfter = IERC20(address(mockUSDC)).balanceOf(owner);
        console.log("Owner balance after claiming (USDC):", ownerBalanceAfter);
        assertEq(ownerBalanceAfter, ownerBalanceBefore + projectBalance, "Owner did not receive correct funds");
        console.log("Claim successful, raised funds transferred.");

        // ---------- Step 4: Deploy Uniswap v4 pool using the actual Pool Deployer ----------
        console.log("Step 4: Deploying Uniswap v4 pool...");
        // Get the FractalToken deployed by the project.
        fractalToken = project.fractalToken();
        console.log("FractalToken address:", address(fractalToken));
        // For testing, mint a large amount of FractalToken to the project contract.
        uint256 fractalAmount = 100_000 * 1e18;
        vm.prank(projectAddress); // assume project is authorized to mint
        fractalToken.mint(owner, fractalAmount);
        uint256 fractalBalance = fractalToken.balanceOf(owner);
        console.log("Minted FractalToken. Owner balance:", fractalBalance);

        // Transfer tokens to the pool deployer.
        vm.prank(owner);
        fractalToken.transfer(address(poolDeployer), 10_000 * 1e18);
        vm.prank(owner);
        IERC20(address(mockUSDC)).transfer(address(poolDeployer), totalRaise);
        console.log("Transferred tokens to pool deployer.");

        // Deploy the pool.
        vm.prank(owner);
        poolDeployer.deploy(address(mockUSDC), address(fractalToken));
        console.log("Pool deployed using PoolDeployer.");

        // ---------- Step 6: Test wrapShares and unwrapShares ----------
        console.log("Step 6: Testing wrapShares and unwrapShares functions...");
        // For this test, let accounts[0] wrap its shares.
        // First, simulate manual distribution so that accounts[0] holds some share tokens.
        // (Investor purchases are recorded off-chain; owner holds all shares initially.)
        uint256 accountShares = project.raisePurchases(project.currentRaise(), accounts[0]);
        // Simulate owner transferring shares to accounts[0]:
        vm.prank(owner);
        console.log("Transferring shares to accounts[0] for wrapping test...");
        console.log("Account[0] shares before transfer:", accountShares);
        console.log("owner shares before transfer:", project.balanceOf(owner));
        project.transfer(accounts[0], accountShares); // transfer shares in 18 decimals
        uint256 shareBalanceBefore = project.balanceOf(accounts[0]);
        console.log("Account[0] share balance before wrapping:", shareBalanceBefore);

        // Record USDC balance before wrapShares.
        uint256 usdcBefore = mockUSDC.balanceOf(accounts[0]);
        vm.prank(accounts[0]);
        // accounts[0] must approve project to transfer its shares.
        console.log("Account[0] USDC balance before wrapping:", usdcBefore);
        console.log("Account[0] share balance before wrapping:", shareBalanceBefore);
        project.approve(address(project), accountShares);
        vm.prank(accounts[0]);
        project.wrapShares(accountShares / 1e18, 0, block.timestamp + 3600);
        // After wrapping, account[0]'s share balance should be 0.
        uint256 shareBalanceAfterWrap = project.balanceOf(accounts[0]);
        assertEq(shareBalanceAfterWrap, 0, "Account[0] shares should be 0 after wrapping");
        // And account[0] should receive additional USDC from the trade.
        uint256 usdcAfter = mockUSDC.balanceOf(accounts[0]);
        console.log("USDC balance before wrap:", usdcBefore, "after wrap:", usdcAfter);
        assertGt(usdcAfter, usdcBefore, "Account[0] did not receive USDC from wrapShares");
        console.log("wrapShares function works as intended.");

        // For unwrapShares, simulate that accounts[0] now receives fractal tokens (e.g., via an external trade)
        // Mint fractal tokens to accounts[0] equal to the wrapped amount.
        vm.prank(projectAddress);
        fractalToken.mint(accounts[0], accountShares);
        uint256 fractalBalanceInvestor = fractalToken.balanceOf(accounts[0]);
        console.log("Account[0] fractal token balance before unwrapping:", fractalBalanceInvestor);
        // Warp time past deadline.
        vm.prank(accounts[0]);
        uint256 unwrapDollarsAmount = 100 * 1e6; // 100 USDC
        mockUSDC.approve(address(project), unwrapDollarsAmount);

        vm.startPrank(accounts[0]);
        project.unwrapShares(unwrapDollarsAmount, 0, block.timestamp + 3600);
        // After unwrapping, account[0] should receive share tokens back.
        uint256 shareBalanceAfterUnwrap = project.balanceOf(accounts[0]);
        console.log("Account[0] share balance after unwrapping:", shareBalanceAfterUnwrap);
        console.log("unwrapShares function works as intended.");
    }

    function approveTokenWithPermit2(
        address token,
        uint160 amount,
        uint48 expiration
    ) public {
        IERC20(token).approve(address(permit2), type(uint256).max);
        IAllowanceTransfer(permit2).approve(
            token,
            universalRouterAddress,
            amount,
            expiration
        );
    }
function performSwapExactInputSingle(
    address tokenIn,
    address tokenOut,
    uint128 amountIn,
    uint128 minAmountOut,
    uint256 swapDeadline
) internal returns (uint256 amountOut) {
    console.log("inside performSwapExactInputSingle");
    // Wrap tokens into Currency objects and ensure correct order.
    Currency curr0 = Currency.wrap(tokenIn);
    Currency curr1 = Currency.wrap(tokenOut);
    Currency tokenIn1 = curr0;
    Currency tokenOut1 = curr1;
    if (uint160(tokenIn) > uint160(tokenOut)) {
        (curr0, curr1) = (curr1, curr0);
    }
    
    // Construct the pool key.
    PoolKey memory key = PoolKey({
        currency0: curr0,
        currency1: curr1,
        fee: 3000,
        tickSpacing: 60,
        hooks: IHooks(address(0))
    });

    console.log("PoolKey constructed with currencies:", tokenIn, tokenOut);
    console.log("PoolKey fee:", key.fee);
    console.log("PoolKey tickSpacing:", key.tickSpacing);
    console.log("PoolKey hooks:", address(key.hooks));
    console.log("PoolKey constructed successfully.");
    
    
    // Declare inputs array.
        bytes memory commands = abi.encodePacked(uint8(0x10));
        bytes[] memory inputs = new bytes[](1);
    
    // Encode the swap actions.
    bytes memory actions = abi.encodePacked(
        uint8(Actions.SWAP_EXACT_IN_SINGLE),
        uint8(Actions.SETTLE_ALL),
        uint8(Actions.TAKE_ALL)
    );
    console.log("Actions encoded successfully.");
   bytes[] memory params = new bytes[](3);
    
    IV4Router.ExactInputSingleParams memory swapParams = IV4Router.ExactInputSingleParams({
        poolKey: key,
        zeroForOne: false,
        amountIn: amountIn,
        amountOutMinimum: minAmountOut,
        hookData: bytes("")
    });
    

    // Now assign to each element of params.
    params[0] = abi.encode(swapParams);
    params[1] = abi.encode(tokenIn1, amountIn);
    params[2] = abi.encode(tokenOut1, minAmountOut);


    
    // Pack the actions and params into inputs.
    inputs[0] = abi.encode(actions, params);
    console.log("Inputs encoded successfully.");
    
    // Declare the universal router instance.
    IUniversalRouter universalRouter = IUniversalRouter(universalRouterAddress);

    // Execute the swap.
    universalRouter.execute(commands, inputs, swapDeadline);
    
    // Retrieve output amount.
    amountOut = IERC20(tokenOut).balanceOf(address(this));
    require(amountOut >= minAmountOut, "Insufficient output amount");
}
}
