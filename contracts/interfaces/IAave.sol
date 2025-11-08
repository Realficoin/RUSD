// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;


interface IAave {
    /// @notice supply assets into a aave protocol
    /// @param asset Address of the supply token
    /// @param amount Amount of assets to supply
    /// @param onBehalfOf The address that will receive the corresponding aTokens
    /// @param referralCode default 0
    function supply(
        address asset,
        uint256 amount,
        address onBehalfOf,
        uint16 referralCode
    ) external payable;

    /// @notice Withdraw assets from aave protocol
    /// @param to recieve address
    /// @param asset Address of the underlying asset (LP token)
    /// @param amount Amount of assets to withdraw
    function withdraw(
        address asset,
        uint256 amount,
        address to
    ) external returns (uint256);


    

    function balanceOf(
        address user
    ) external view returns (uint256);
}