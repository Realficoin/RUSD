// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
* @dev Adapter 统一接口：任何被聚合的协议都需实现该接口。
*/
interface ILendingAdapter {
    /// @notice 适配器名称（例如 "AaveV3"）
    //function name() external view returns (string memory);
    /// @notice 基础资产（例如 USDC 地址）
    function underlying() external view returns (address);
    /// @notice 存入 underlying，返回实际存入金额（考虑到可能的小额差异）
    function deposit(uint256 amount) external returns (uint256 deposited);
    /// @notice 从适配器赎回 underlying 到调用者（Vault），返回实际赎回金额
    function withdraw(uint256 amount) external returns (uint256 withdrawn);

    /// @notice 适配器目前持有的总资产（以 underlying 计）
    function totalAssets() external view returns (uint256);




    
    // /// @notice 估算 APY 或 APR（以 1e18 为 100%）
    // function apr() external view returns (uint256);
    // /// @notice 将 Adapter 中的收益复投（若协议需要）
    // function harvest() external returns (uint256 gained);
}