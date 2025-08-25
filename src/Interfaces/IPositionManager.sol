interface IPositionManager {
    struct MintParams {
        address token0;
        address token1;
        uint24 fee;           // For example, 3000 for a 0.3% fee tier
        int24 tickLower;      // Lower boundary for liquidity
        int24 tickUpper;      // Upper boundary for liquidity
        uint160 sqrtPriceX96; // Initial price expressed in Q96.96 format
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }
    function mint(MintParams calldata params)
        external
        returns (
            uint256 tokenId,
            uint128 liquidity,
            uint256 amount0,
            uint256 amount1
        );
}