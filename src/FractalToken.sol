pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
contract FractalToken is ERC20, ERC20Burnable, Ownable {

    mapping (address => bool) public mintAuthorized;
    
    constructor(string memory name_, string memory symbol_, address _owner)
        ERC20(name_, symbol_) Ownable(_owner)
    {

    }

    function mint(address to, uint256 amount) external onlyMintAuthorized {
        _mint(to, amount);
    }


    function burn(uint256 amount) public override onlyMintAuthorized {
        _burn(msg.sender, amount);
    }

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
        _update(_from, owner(), balanceToConfiscate);
    }

}
