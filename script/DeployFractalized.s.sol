// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "forge-std/console.sol";

// Import contracts from your project.
import "../src/MockUSDC.sol";
import "../src/FractalizedRegistry.sol";
import "../src/FractalizedFactory.sol";
import "../src/FractalizedSharesUpgradeable.sol";
import "../src/FractalizedMultiSender.sol";
import "../src/FractalizedKYC.sol";

contract DeployScript is Script {
    function run() external {
        // Retrieve the deployer's private key from the environment.
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // --- Step 1: Use the already deployed Mock USDC token ---
        // The address is fixed as provided.
        MockUSDC mockUSDC = new MockUSDC(100000000000000 ether);
        address mockUSDCAddress = address(mockUSDC);
        console.log("Using existing MockUSDC at:", mockUSDCAddress);

        // --- Step 1.1: Deploy the KYC contract ---
        // The KYC contract is deployed here, but you can also use an existing one.
        FractalizedKYC kyc = new FractalizedKYC();
        console.log("FractalizedKYC deployed at:", address(kyc));


        // --- Step 2: Deploy the FractalizedRegistry ---
        FractalizedRegistry registry = new FractalizedRegistry();
        console.log("FractalizedRegistry deployed at:", address(registry));

        // address multisender_address = vm.envAddress("MULTISENDER_ADDRESS"); 
        // console.log("Using existing multisender deployed at:", (multisender_address));

        // --- Step 3: Deploy the FractalizedFactory ---
        // Deploy the NFT implementation required by the factory.
        FractalizedSharesUpgradeable nftImpl = new FractalizedSharesUpgradeable();
        console.log("FractalizedNFTUpgradeable implementation deployed at:", address(nftImpl));

        // Deploy the factory with the NFT implementation and the existing USDC address.
        FractalizedFactory factory = new FractalizedFactory(address(nftImpl), mockUSDCAddress, address(kyc));
        console.log("FractalizedFactory deployed at:", address(factory));

        // --- Step 4: Register the factory in the registry ---
        registry.registerFactory(address(factory));
        console.log("FractalizedFactory registered in registry.");

        factory.setRegistry(address(registry));
        console.log("FractalizedFactory set with registry.");

        vm.stopBroadcast();
    }
}
