// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {IPositionManager} from "@v4-periphery/src/interfaces/IPositionManager.sol";
import {IHooks} from "@uniswap/v4-core/src/interfaces/IHooks.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {LiquidityAmounts} from "@uniswap/v4-core/test/utils/LiquidityAmounts.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
// Import IERC20Metadata to access decimals()
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {IAllowanceTransfer} from "@v4-periphery/lib/permit2/src/interfaces/IAllowanceTransfer.sol";
import {Actions} from "@v4-periphery/src/libraries/Actions.sol";

import {SafeCallback} from "v4-periphery/src/base/SafeCallback.sol";


contract PoolDeployer is SafeCallback {
    // Pool-related state.
    PoolKey public poolkey;
    Currency public currency0;
    Currency public currency1;
    IHooks public hookContract = IHooks(address(0));
    uint24 public lpFee = 3000;
    int24 public tickSpacing = 60;
    // startingPrice is expressed in Q64.96 format.
    uint160 public startingPrice = 79228162514264337593543950336;

    // Position manager instance (set via its fixed address below).
    IPositionManager public positionManager;

    // Token addresses.
    address public currency0Address;
    address public currency1Address;

    // Fixed addresses for pool/position managers and Permit2.
    address public poolManagerAddress = 0x360E68faCcca8cA495c1B759Fd9EEe466db9FB32;
    address public positionManagerAddress = 0xd88F38F930b7952f2DB2432Cb002E7abbF3dD869;
    address public permit2 = 0x000000000022D473030F116dDEE9F6B43aC78BA3;

    // Stored operations array used for multicall.
    bytes[] public params = new bytes[](2);

    /// @notice Constructor only needs the pool manager instance.
    constructor(IPoolManager _poolManager) SafeCallback(_poolManager) {
        // Nothing else is set here; token addresses will be provided via deploy().
    }

    /// @notice Single deploy function to initialize the pool and add liquidity.
    /// @param _token0 Address of one token.
    /// @param _token1 Address of the other token.
    ///
    /// This function wraps the tokens as Currency, enforces correct order (currency0 < currency1),
    /// builds the PoolKey, and then executes the liquidity addition via multicall.
    function deploy(address _token0, address _token1) external {
        require(poolkey.fee == 0, "Pool already initialized");

        // Wrap tokens as Currency and ensure ordering.
        Currency temp0 = Currency.wrap(_token0);
        Currency temp1 = Currency.wrap(_token1);
        if (uint160(_token0) > uint160(_token1)) {
            (temp0, temp1) = (temp1, temp0);
            (_token0, _token1) = (_token1, _token0);
        }
        currency0 = temp0;
        currency1 = temp1;
        currency0Address = _token0;
        currency1Address = _token1;

        // Build the PoolKey.
        poolkey = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: lpFee,
            tickSpacing: tickSpacing,
            hooks: hookContract
        });

        // Execute pool initialization and liquidity addition.
        initializePoolAndAddLiquidity();
    }

    /// @notice Initializes the pool and adds liquidity via a multicall.
    function initializePoolAndAddLiquidity() public {
        // First, encode the pool initialization.
        params[0] = abi.encodeWithSelector(
            IPositionManager(positionManagerAddress).initializePool.selector,
            poolkey,
            startingPrice
        );

        // Build the actions payload. In this example we first mint a position then settle.
        bytes memory actions = abi.encodePacked(
            uint8(Actions.MINT_POSITION),
            uint8(Actions.SETTLE_PAIR)
        );

        // Use wide tick bounds.
        int24 tickLower = -887220;
        int24 tickUpper = 887220;
        uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);

        // --- DECIMALS HANDLING ---
        // Retrieve decimals for each token using IERC20Metadata.
        uint8 decimals0 = IERC20Metadata(currency0Address).decimals();
        uint8 decimals1 = IERC20Metadata(currency1Address).decimals();
        // Use 1 unit of each token in its native decimals.
        uint256 amount0ForLiquidity = 10 * 10 ** uint256(decimals0);
        uint256 amount1ForLiquidity = 1000 * 10 ** uint256(decimals1);



        // Calculate liquidity based on the appropriate token amounts.
        uint256 liquidity = LiquidityAmounts.getLiquidityForAmounts(
            startingPrice,
            sqrtPriceLower,
            sqrtPriceUpper,
            amount0ForLiquidity,
            amount1ForLiquidity
        );

        // Set maximum token amounts (with a tiny extra amount for token0).
        uint256 amount0Max = amount0ForLiquidity + 1;
        uint256 amount1Max = amount1ForLiquidity + 1;
        address recipient = address(this);
        uint256 deadline_ = block.timestamp + 60;

        // Build mint parameters.
        bytes[] memory mintParams = new bytes[](2);
        mintParams[0] = abi.encode(
            poolkey,
            tickLower,
            tickUpper,
            liquidity,
            amount0Max,
            amount1Max,
            recipient,
            "" // empty hookData
        );
        mintParams[1] = abi.encode(poolkey.currency0, poolkey.currency1);

        // Encode the liquidity modification call.
        params[1] = abi.encodeWithSelector(
            IPositionManager(positionManagerAddress).modifyLiquidities.selector,
            abi.encode(actions, mintParams),
            deadline_
        );

        // Approve Permit2 for both tokens.
        uint48 expiry = uint48(block.timestamp + 1 days);
        IERC20(currency0Address).approve(address(permit2), type(uint256).max);
        IAllowanceTransfer(permit2).approve(
            currency0Address,
            positionManagerAddress,
            type(uint160).max,
            expiry
        );
        IERC20(currency1Address).approve(address(permit2), type(uint256).max);
        IAllowanceTransfer(permit2).approve(
            currency1Address,
            positionManagerAddress,
            type(uint160).max,
            expiry
        );

        // Execute the operations via multicall.
        IPositionManager(positionManagerAddress).multicall(params);
    }

    /// @notice Unlock callback implementation.
    /// @dev This callback is triggered by the PoolManager.unlock flow.
    function _unlockCallback(
        bytes calldata /* data */
    ) internal override returns (bytes memory) {
        // Rebuild operations to mint liquidity.
        params[0] = abi.encodeWithSelector(
            IPositionManager(positionManagerAddress).initializePool.selector,
            poolkey,
            startingPrice
        );

        bytes memory actions = abi.encodePacked(
            uint8(Actions.MINT_POSITION),
            uint8(Actions.SETTLE_PAIR)
        );

        int24 tickLower = -887200;
        int24 tickUpper = 887200;
        uint160 sqrtPriceLower = TickMath.getSqrtPriceAtTick(tickLower);
        uint160 sqrtPriceUpper = TickMath.getSqrtPriceAtTick(tickUpper);

        // --- DECIMALS HANDLING ---
        // Retrieve decimals for each token.
        uint8 decimals0 = IERC20Metadata(currency0Address).decimals();
        uint8 decimals1 = IERC20Metadata(currency1Address).decimals();
        uint256 amount0ForLiquidity = 1000 ** uint256(decimals0);
        uint256 amount1ForLiquidity = 1000 ** uint256(decimals1);



        uint256 liquidity = LiquidityAmounts.getLiquidityForAmounts(
            startingPrice,
            sqrtPriceLower,
            sqrtPriceUpper,
            amount0ForLiquidity,
            amount1ForLiquidity
        );

        // Use token amounts without the extra 1 wei.
        uint256 amount0Max = amount0ForLiquidity;
        uint256 amount1Max = amount1ForLiquidity;
        address recipient = address(this);
        uint256 deadline_ = block.timestamp + 60;

        bytes[] memory mintParams = new bytes[](2);
        mintParams[0] = abi.encode(
            poolkey,
            tickLower,
            tickUpper,
            liquidity,
            amount0Max,
            amount1Max,
            recipient,
            "" // empty hookData
        );
        mintParams[1] = abi.encode(poolkey.currency0, poolkey.currency1);

        params[1] = abi.encodeWithSelector(
            IPositionManager(positionManagerAddress).modifyLiquidities.selector,
            abi.encode(actions, mintParams),
            deadline_
        );

        uint48 expiry = uint48(block.timestamp + 1 days);
        IERC20(currency0Address).approve(address(permit2), type(uint256).max);
        IAllowanceTransfer(permit2).approve(
            currency0Address,
            positionManagerAddress,
            type(uint160).max,
            expiry
        );
        IERC20(currency1Address).approve(address(permit2), type(uint256).max);
        IAllowanceTransfer(permit2).approve(
            currency1Address,
            positionManagerAddress,
            type(uint160).max,
            expiry
        );

        IPositionManager(positionManagerAddress).multicall(params);
        IPoolManager(poolManagerAddress).initialize(poolkey, startingPrice);
        return "";
    }
}
