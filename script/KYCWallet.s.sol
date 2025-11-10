// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "forge-std/console.sol";
import "../src/FractalizedKYC.sol";

contract KYCWalletScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        
        address kycContractAddress = 0xf1c45FAa3848cBEFfa4d6F266cdaa54C176A9491;
        address walletToKYC = 0x6E3cbE25121b1590BBb96F8621d117E5c822a0BD;
        
        vm.startBroadcast(deployerPrivateKey);
        
        FractalizedKYC kyc = FractalizedKYC(kycContractAddress);
        
        console.log("KYCing wallet:", walletToKYC);
        kyc.markKnownUser(walletToKYC);
        console.log("Wallet KYC approved successfully");
        
        vm.stopBroadcast();
    }
}