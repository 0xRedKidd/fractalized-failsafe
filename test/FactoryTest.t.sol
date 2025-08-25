// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "../src/FractalizedFactory.sol";
import "../src/FractalizedSharesUpgradeable.sol";
import "../src/MockUSDC.sol";
import "../src/FractalizedRegistry.sol";
import "../src/FractalizedKYC.sol";



contract FactoryTest is Test {
    FractalizedFactory factory;
    FractalizedSharesUpgradeable impl;
    MockUSDC mockUSDC;
    FractalizedRegistry registry;
    FractalizedKYC kyc;

    function setUp() public {

        //setyup owner
        address owner = address(this);

        // Deploy the KYC contract.
        kyc = new FractalizedKYC();
        // Deploy the mock USDC contract.

        // Deploy the implementation contract (ERC20-based sale contract).
        impl = new FractalizedSharesUpgradeable();
        // Deploy a mock USDC token with an initial supply.
        mockUSDC = new MockUSDC(1_000_000_000 * 1e6);
        
        // Deploy the factory with the implementation and USDC addresses.
        factory = new FractalizedFactory(address(impl), address(owner), address(kyc));
        
        // Deploy the registry contract.
        registry = new FractalizedRegistry();
        
        // Register the factory with the registry.
        registry.registerFactory(address(factory));
        
        // Set the registry in the factory.
        factory.setRegistry(address(registry));
    }

    function testCreateProject() public {
        // Set a funding deadline 1 day ahead.
        uint256 deadline = block.timestamp + 1 days;
        
        // Create a new project through the factory.
        // Passing address(0) for _fractalToken triggers deployment of a new FractalToken.
        address projectAddress = factory.createProject(
            "Test Project",         // Name
            "TPROJ",                // Symbol
            10000,                  // Total USDC to be raised
            100,                    // Price per share             // Funding deadline
            address(0),             // Deploy a new FractalToken
            10                      // Liquidity portion (10%)
        );

        // Retrieve the deployed project.
        FractalizedSharesUpgradeable project = FractalizedSharesUpgradeable(projectAddress);
        
        // Verify that the project owner is the caller (this test contract).
        assertEq(project.owner(), address(this), "Owner should be the project creator");
        
   

        // Confirm that the project is registered in the registry.
     address[] memory projects = registry.getDeployedProjects();
        bool found = false;
        for (uint256 i = 0; i < projects.length; i++) {
            if (projects[i] == projectAddress) {
                found = true;
                break;
            }
        }
        assertTrue(found, "Project should be registered in the registry");
    }
}
