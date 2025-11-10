// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import "../src/FractalizedFactory.sol";
import "../src/FractalizedSharesUpgradeable.sol";
import "../src/FractalToken.sol";

contract StartBuenosAiresRaiseScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address factoryAddress = vm.envAddress("FACTORY_ADDRESS");
        
        vm.startBroadcast(deployerPrivateKey);

        FractalizedFactory factory = FractalizedFactory(factoryAddress);
        
        // Buenos Aires project parameters
        string memory name = "Buenos Aires 2";
        string memory symbol = "BSAS2";
        uint256 totalRaise = 100_000 * 1e6; // 100k USDC (6 decimals)
        uint256 sharePrice = 1000 * 1e6;    // 1000 USDC per share
        uint256 liquidityPortion = 10;       // 10% for liquidity
        
        console.log("Creating Buenos Aires project...");
        console.log("Total Raise:", totalRaise);
        console.log("Share Price:", sharePrice);
        console.log("Liquidity Portion:", liquidityPortion, "%");
        
        address projectAddress = factory.createProject(
            name,
            symbol,
            totalRaise,
            sharePrice,
            address(0), // Deploy new FractalToken
            liquidityPortion
        );
        
        FractalizedSharesUpgradeable project = FractalizedSharesUpgradeable(projectAddress);
        address fractalTokenAddress = address(project.fractalToken());
        
        console.log("=== BUENOS AIRES RAISE CREATED ===");
        console.log("Shares Contract Address:", projectAddress);
        console.log("Fractal Token Address:", fractalTokenAddress);
        console.log("Max Shares:", project.maxShares());
        console.log("Liquidity Shares:", project.liquidityShares());
        
        vm.stopBroadcast();
    }
}