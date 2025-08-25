// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/proxy/Clones.sol";
import "./FractalizedSharesUpgradeable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract FractalizedRegistry is Ownable {
    using Clones for address;

   event projectRegistered(address indexed erc20, address indexed projectAddress, string name);
   address[] public deployedProjects;
   mapping (address => bool) public registeredFactories;


   constructor() Ownable(msg.sender) {
   }
    function registerProject(
        string memory name_,
        address projectAddress,
        address erc20
    ) external onlyFactory returns (address) {
        deployedProjects.push(projectAddress);
        emit projectRegistered(erc20, projectAddress, name_);
        return projectAddress;
    }
    function getDeployedProjects() external view returns (address[] memory) {
        return deployedProjects;
    }
    modifier onlyFactory() {
        require(registeredFactories[msg.sender], "Only factory can call this function");
        _;
    }
    function registerFactory(address factory) external onlyOwner {
        registeredFactories[factory] = true;
    }

    function unregisterFactory(address factory) external onlyOwner {
        registeredFactories[factory] = false;
    }
}
