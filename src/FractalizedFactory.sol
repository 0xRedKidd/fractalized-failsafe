// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/proxy/Clones.sol";
import "./FractalizedSharesUpgradeable.sol";
import "./FractalizedRegistry.sol";
import "./FractalToken.sol";
import "@openzeppelin/contracts/access/Ownable.sol";


contract FractalizedFactory is Ownable {
    using Clones for address;


    FractalizedRegistry public registry;
    FractalToken public fractalToken;
    address public immutable fractalizedNFTImplementation;
    address public usdcAddress;
    address public kycContract;


    address[] public deployedProjects;


    event ProjectCreated(address indexed projectAddress, string name, uint256 totalRaise, uint256 sharePrice);

    constructor(address _implementation, address _usdcAddress, address _kycContract) Ownable(msg.sender) {
        fractalizedNFTImplementation = _implementation;
        usdcAddress = _usdcAddress;
        kycContract = _kycContract;
    }

    function createProject(
        string memory name,
        string memory symbol,
        uint256 totalRaise,
        uint256 sharePrice,
        address _fractalToken,
        uint256 liquidityPortion
    ) external onlyOwner returns (address)  {
        address clone = Clones.clone(fractalizedNFTImplementation);

        if (_fractalToken == address(0)) {
            fractalToken = new FractalToken(name, symbol, address(this));
        } else {
            fractalToken = FractalToken(_fractalToken);
        }

        fractalToken.setMintAuthorized(clone);
        address fractalTokenAddress = FractalizedSharesUpgradeable(clone).initialize(
            name,
            symbol,
            usdcAddress,
            totalRaise,
            sharePrice,
            msg.sender,
            address(fractalToken),
            liquidityPortion,
            kycContract
        );

        registry.registerProject(name, clone, fractalTokenAddress);
        FractalizedSharesUpgradeable(clone).transferOwnership(msg.sender);


        deployedProjects.push(clone);
        fractalToken.transferOwnership(msg.sender);
        emit ProjectCreated(clone, name, totalRaise, sharePrice);
        return address(clone);
    }


    function getDeployedProjects() external view returns (address[] memory) {
        return deployedProjects;
    }

    function setRegistry(address _registry) external onlyOwner() {
        registry = FractalizedRegistry(_registry);
    }
}
