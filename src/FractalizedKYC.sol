pragma solidity ^0.8.0;

import "@openzeppelin/contracts/access/Ownable.sol";
contract FractalizedKYC is Ownable(msg.sender) {
    mapping(address => bool) private _kyced;


    event KYCed(address indexed account);


    function isKYC(address account) external view returns (bool) {
        return _kyced[account];
    }


    function markKnownUser(address account) external onlyOwner {
        require(!_kyced[account], "KYCRegistry: already KYCed");
        _kyced[account] = true;
        emit KYCed(account);
    }


    function markUnknownUser(address account) external onlyOwner {
        require(_kyced[account], "KYCRegistry: not KYCed");
        _kyced[account] = false;
        emit KYCed(account);
    }
}
