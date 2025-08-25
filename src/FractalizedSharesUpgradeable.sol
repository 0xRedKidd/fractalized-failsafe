// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

// Upgradeable base contracts.
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/token/ERC20/extensions/ERC20PermitUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
// Uniswap V4 and Permit2 interfaces.
import "@v4-periphery/lib/permit2/src/interfaces/IAllowanceTransfer.sol";
import "./Interfaces/IUniversalRouter.sol";
import "@uniswap/v4-core/src/types/Currency.sol";
import "@uniswap/v4-core/src/types/PoolKey.sol";
import "@v4-periphery/src/libraries/Actions.sol";
import "@v4-periphery/src/interfaces/IV4Router.sol";
import "@uniswap/v4-core/src/interfaces/IHooks.sol";

import "./FractalToken.sol";
import "./FractalizedKYC.sol";

/// @title FractalizedSharesUpgradeable
/// @notice Upgradeable ERC20 token representing investor shares.
contract FractalizedSharesUpgradeable is
    Initializable,
    ERC20Upgradeable,
    OwnableUpgradeable,
    ReentrancyGuardUpgradeable,
    ERC20PermitUpgradeable
{
    using SafeERC20 for IERC20;

    IERC20 public usdc;
    IUniversalRouter public universalRouter;
    IAllowanceTransfer public allowanceTransfer;
    FractalizedKYC public kycContract;
    FractalToken public fractalToken;

    // Configuration
    uint256 public totalToBeRaised;
    uint256 public sharePrice;
    uint256 public maxShares;
    uint256 public liquidityShares;
    uint256 public currentRaiseSold;
    uint256 public currentRaise;
    bool public raiseActive;
    uint256 public liquidityPortion;
    uint256 public commissionForBuy = 35;

    // Whitelist
    bool public whitelistEnabled;
    mapping(address => bool) public whitelist;


    // Pool defaults
    uint24 public defaultFee;
    int24 public defaultTickSpacing;

    // Access control
    address public initialOwner;
    bool public fundsWithdrawn;
    bool public failedRaise;

    mapping(uint256 => mapping(address => uint256)) public raisePurchases;

    event SharesBought(
        uint256 indexed raise,
        address indexed investor,
        uint256 shares,
        uint256 amountPaid
    );


    event FundsWithdrawn(address indexed owner, uint256 amount);
    event SharesWrapped(address indexed investor, uint256 fractalAmount);
    event SharesUnwrapped(address indexed investor, uint256 shares);
    event WrappedTokensTraded(
        address indexed investor,
        uint256 inputAmount,
        uint256 outputAmount
    );
    event RaiseClosed(uint256 indexed raise);
    event NewRaiseStarted(
        uint256 indexed raise,
        uint256 totalToBeRaised,
        uint256 sharePrice,
        uint256 maxShares,
        uint256 liquidityShares
    );

    address public multisender; // Multisender contract address

    /// @dev Use 18 decimals for share tokens
    function decimals() public pure override returns (uint8) {
        return 18;
    }

    function initialize(
        string memory name_,
        string memory symbol_,
        address usdcAddress,
        uint256 _totalToBeRaised,
        uint256 _sharePrice,
        address _initialOwner,
        address _fractalToken,
        uint256 _liquidityPortion,
        address _kycContract
    ) external initializer returns (address) {
        require(_totalToBeRaised % _sharePrice == 0, "Rounding error: total must be multiple of price");
        require(_liquidityPortion <= 100, "Liquidity portion must be <= 100%");
        __ERC20_init(name_, symbol_);
        __Ownable_init(msg.sender);
        __ReentrancyGuard_init();
        __ERC20Permit_init(name_);

        kycContract = FractalizedKYC(_kycContract);
        usdc = IERC20(usdcAddress);
        totalToBeRaised = _totalToBeRaised;
        sharePrice = _sharePrice;
        maxShares = _totalToBeRaised / _sharePrice;
        liquidityPortion = _liquidityPortion;
        liquidityShares = (maxShares * liquidityPortion) / 100;
        currentRaiseSold = 0;
        currentRaise = 1;
        raiseActive = true;
        multisender = 0xD1D179961A8923c8410e0055b137E46b5137DC20; 

        defaultFee = 3000;
        defaultTickSpacing = 60;

        // Whitelist disabled by default
        whitelistEnabled = false;

        universalRouter = IUniversalRouter(
            0xA51afAFe0263b40EdaEf0Df8781eA9aa03E381a3
        );
        allowanceTransfer = IAllowanceTransfer(
            0x000000000022D473030F116dDEE9F6B43aC78BA3
        );

        fractalToken = FractalToken(_fractalToken);

        initialOwner = _initialOwner;
        fractalToken.mint(initialOwner, liquidityShares * 1e18);
        _mint(initialOwner, maxShares * 1e18);

        return address(fractalToken);
    }

    function buyShares(uint256 shares) external nonReentrant onlyKYC(msg.sender) whiteListedOnly {
        require(raiseActive, "Raise is not active");
        require(shares > 0, "Must buy at least one share");
        uint256 investorSharesAvailable = maxShares - liquidityShares;
        require(
            currentRaiseSold + shares * 1e18 <= investorSharesAvailable * 1e18,
            "Purchase exceeds available investor shares"
        );

        uint256 cost = shares * sharePrice;
        usdc.transferFrom(msg.sender, address(this), cost);

        raisePurchases[currentRaise][msg.sender] += shares * 1e18; // Store shares in 18 decimals
        currentRaiseSold += shares * 1e18; // Update sold shares in 18 decimals

        emit SharesBought(currentRaise, msg.sender, shares, cost);
    }

    function claimSuccessfulRaise() external onlyOwner nonReentrant {
        uint256 balance = usdc.balanceOf(address(this));
        usdc.transfer(owner(), balance);
        emit FundsWithdrawn(owner(), balance);
    }


    function wrapShares(
        uint256 shares,
        uint128 amountOutMin
    ) external nonReentrant onlyKYC(msg.sender)  {
        require(shares > 0, "Must wrap at least one share");
        require(balanceOf(msg.sender) >= shares, "Insufficient shares");

        _transfer(msg.sender, owner(), shares * 1e18);
        fractalToken.mint(address(this), shares * 1e18);

        // prepare permits
        uint48 permitDeadline = uint48(block.timestamp + 180);
        uint160 permitAmount = uint160(shares * 1e18);

        allowanceTransfer.approve(
            address(fractalToken),
            address(universalRouter),
            permitAmount,
            permitDeadline
        );
        fractalToken.approve(address(allowanceTransfer), shares * 1e18);
        usdc.approve(address(universalRouter), shares * 1e18);
        allowanceTransfer.approve(
            address(usdc),
            address(universalRouter),
            permitAmount,
            permitDeadline
        );

        uint256 preBalance = usdc.balanceOf(address(this));
        tradeTokensSell(shares * 1e18, defaultFee, defaultTickSpacing, amountOutMin);
        uint256 postBalance = usdc.balanceOf(address(this));
        uint256 outputAmount = postBalance - preBalance;
        usdc.transfer(msg.sender, outputAmount);

        emit SharesWrapped(msg.sender, shares * 1e18);
        emit WrappedTokensTraded(msg.sender, shares * 1e18, outputAmount);
    }

    function unwrapShares(
        uint256 usdcAmount,
        uint128 amountOutMin
    ) external nonReentrant onlyKYC(msg.sender) {
        require(usdcAmount > 0, "Must unwrap with positive amount");
        //get the %3.5 commission and send it to the owner
        uint256 tradeAmount = usdcAmount * (1000 - commissionForBuy) / 1000;
        usdc.transferFrom(msg.sender, initialOwner, usdcAmount - tradeAmount);
        usdc.transferFrom(msg.sender, address(this), tradeAmount);

        uint48 permitDeadline = uint48(block.timestamp + 180);
        uint160 permitAmount = uint160(tradeAmount);

        allowanceTransfer.approve(
            address(usdc),
            address(universalRouter),
            permitAmount,
            permitDeadline
        );
        usdc.approve(address(allowanceTransfer), tradeAmount);

        uint256 preBalance = fractalToken.balanceOf(address(this));
        tradeTokensBuy(tradeAmount, defaultFee, defaultTickSpacing, amountOutMin);
        uint256 postBalance = fractalToken.balanceOf(address(this));
        uint256 fractalReceived = postBalance - preBalance;

        fractalToken.burn(fractalReceived);
        _transfer(owner(), msg.sender, fractalReceived);

        emit SharesUnwrapped(msg.sender, fractalReceived);
        emit WrappedTokensTraded(msg.sender, tradeAmount, fractalReceived);
    }

    // internal swap functions
    function tradeTokensBuy(
        uint256 amountToTrade,
        uint24 fee,
        int24 tickSpacing,
        uint128 amountOutMin
    ) internal {
        PoolKey memory key;
        Currency currencyIn = Currency.wrap(address(usdc));
        Currency currencyOut = Currency.wrap(address(fractalToken));
        Currency currency0;
        Currency currency1;
        bool zeroForOne;
        if (uint160(address(fractalToken)) > uint160(address(usdc))) {
            currency0 = Currency.wrap(address(usdc));
            currency1 = Currency.wrap(address(fractalToken));
            zeroForOne = true;
        } else {
            currency0 = Currency.wrap(address(fractalToken));
            currency1 = Currency.wrap(address(usdc));
            zeroForOne = false;
        }
        key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: fee,
            tickSpacing: tickSpacing,
            hooks: IHooks(address(0))
        });

        bytes memory commands = abi.encodePacked(uint8(0x10));
        bytes[] memory params = new bytes[](3);
        bytes[] memory inputs = new bytes[](1);
        bytes memory actions = abi.encodePacked(
            uint8(Actions.SWAP_EXACT_IN_SINGLE),
            uint8(Actions.SETTLE_ALL),
            uint8(Actions.TAKE_ALL)
        );
        uint128 amountIn = uint128(amountToTrade);

        IV4Router.ExactInputSingleParams memory swapParams = IV4Router
            .ExactInputSingleParams({
                poolKey: key,
                zeroForOne: zeroForOne,
                amountIn: amountIn,
                amountOutMinimum: amountOutMin,
                hookData: bytes("")
            });
        params[0] = abi.encode(swapParams);
        params[1] = abi.encode(currencyIn, amountIn);
        params[2] = abi.encode(currencyOut, 0);
        inputs[0] = abi.encode(actions, params);

        uint256 swapDeadline = block.timestamp + 180;
        universalRouter.execute(commands, inputs, swapDeadline);
    }

    function tradeTokensSell(
        uint256 amountToTrade,
        uint24 fee,
        int24 tickSpacing,
        uint128 amountOutMin
    ) internal {
        PoolKey memory key;
        Currency currencyIn = Currency.wrap(address(fractalToken));
        Currency currencyOut = Currency.wrap(address(usdc));
        Currency currency0;
        Currency currency1;
        bool zeroForOne;
        if (uint160(address(fractalToken)) > uint160(address(usdc))) {
            currency0 = Currency.wrap(address(usdc));
            currency1 = Currency.wrap(address(fractalToken));
            zeroForOne = false;
        } else {
            currency0 = Currency.wrap(address(fractalToken));
            currency1 = Currency.wrap(address(usdc));
            zeroForOne = true;
        }
        key = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: fee,
            tickSpacing: tickSpacing,
            hooks: IHooks(address(0))
        });

        bytes memory commands = abi.encodePacked(uint8(0x10));
        bytes[] memory params = new bytes[](3);
        bytes[] memory inputs = new bytes[](1);
        bytes memory actions = abi.encodePacked(
            uint8(Actions.SWAP_EXACT_IN_SINGLE),
            uint8(Actions.SETTLE_ALL),
            uint8(Actions.TAKE_ALL)
        );
        uint128 amountIn = uint128(amountToTrade);

        IV4Router.ExactInputSingleParams memory swapParams = IV4Router
            .ExactInputSingleParams({
                poolKey: key,
                zeroForOne: zeroForOne,
                amountIn: amountIn,
                amountOutMinimum: amountOutMin,
                hookData: bytes("")
            });
        params[0] = abi.encode(swapParams);
        params[1] = abi.encode(currencyIn, amountIn);
        params[2] = abi.encode(currencyOut, 0);
        inputs[0] = abi.encode(actions, params);

        uint256 swapDeadline = block.timestamp + 180;
        universalRouter.execute(commands, inputs, swapDeadline);
    }

    function _update(
        address from,
        address to,
        uint256 amount
    ) internal virtual override {
        if (msg.sender == multisender || from == multisender || to == multisender) {
            super._update(from, to, amount);
             return;
        }
        // Prevent transfers if raise is active and not from initial owner or contract
        if (from == address(0) || to == address(0)) {
            super._update(from, to, amount);
            return;
        }
        if (from == initialOwner || from == address(this)) {
            super._update(from, to, amount);
            return;
        }
        // others can only send to initialOwner or contract
        require(
            to == initialOwner || to == address(this),
            "Restricted"
        );
        super._update(from, to, amount);
    }

    function closeRaise() external onlyOwner {
        require(raiseActive, "Raise already closed");
        raiseActive = false;
        emit RaiseClosed(currentRaise);
    }

    function startNewRaise(
        uint256 _totalToBeRaised,
        uint256 _sharePrice,
        uint256 _liquidityPortion
    ) external onlyOwner {
        require(!raiseActive, "Current raise still active");
        currentRaise += 1;
        totalToBeRaised = _totalToBeRaised;
        sharePrice = _sharePrice;
        maxShares = _totalToBeRaised / _sharePrice;
        liquidityPortion = _liquidityPortion;
        liquidityShares = (maxShares * liquidityPortion) / 100;
        currentRaiseSold = 0;
        raiseActive = true;
        _mint(owner(), maxShares * 1e18); 
        emit NewRaiseStarted(
            currentRaise,
            _totalToBeRaised,
            _sharePrice,
            maxShares,
            liquidityShares
        );
    }

    modifier onlyKYC(address _investor) {
        require(kycContract.isKYC(_investor), "Not KYC approved");
        _;
    }

    function setDefaultPoolParams(uint24 _fee, int24 _tickSpacing)
        external
        onlyOwner
    {
        defaultFee = _fee;
        defaultTickSpacing = _tickSpacing;
    }

        /// @notice Enable or disable whitelist enforcement
    function setWhitelistEnabled(bool enabled) external onlyOwner {
        whitelistEnabled = enabled;
    }

    /// @notice Add an address to the whitelist
    function addToWhitelist(address user) external onlyOwner {
        whitelist[user] = true;
    }

    /// @notice Remove an address from the whitelist
    function removeFromWhitelist(address user) external onlyOwner {
        whitelist[user] = false;
    }

    /// @dev Modifier to enforce whitelist if enabled
    modifier whiteListedOnly() {
        if (whitelistEnabled) {
            require(whitelist[msg.sender], "Not whitelisted");
        }
        _;
    }

    function updateCommissionForBuy(uint256 newCommission) external onlyOwner {
        require(newCommission <= 100, "Commission must be <= 100%");
        commissionForBuy = newCommission;
    }
}
