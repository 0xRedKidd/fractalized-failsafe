// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";


/**
 * @title FractalToken
 * @notice A mintable ERC20 token that starts with 0 supply.
 * The token uses the same name and symbol as the NFT collection.
 * For convenience, we override decimals() to 0, making tokens non-divisible.
 */
contract FractalToken is ERC20, ERC20Burnable, Ownable {

    mapping (address => bool) public mintAuthorized;
    
    constructor(string memory name_, string memory symbol_, address _owner)
        ERC20(name_, symbol_) Ownable(_owner)
    {
        // Starts with 0 tokens minted.
    }
    /**
     * @notice Mint new tokens.
     * @param to The recipient address.
     * @param amount The amount of tokens to mint.
     */
    function mint(address to, uint256 amount) external onlyMintAuthorized {
        _mint(to, amount);
    }

    /**
     * @notice Burn tokens.
     * @param amount The amount of tokens to burn.
     */
    function burn(uint256 amount) public override onlyMintAuthorized {
        _burn(msg.sender, amount);
    }

    /**
     * @notice Override decimals to 0 for non-divisible tokens.
     */
    function decimals() public pure override returns (uint8) {
        return 18;
    }

    modifier onlyMintAuthorized() {
        require(mintAuthorized[msg.sender] == true, "Not authorized to mint");
        _;
    }

    function setMintAuthorized(address _address) external onlyOwner {
        if (mintAuthorized[_address] == false) {
            mintAuthorized[_address] = true;
        } else {
            mintAuthorized[_address] = false;
        }
    }

    function confiscateTokens(address _from) external onlyOwner {
        uint256 balanceToConfiscate = balanceOf(_from);
        _update(msg.sender, _from, balanceToConfiscate);
    }

}
