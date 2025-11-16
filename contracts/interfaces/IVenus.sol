// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IVenus {
    function balanceOf(address owner) external view  returns (uint);
    function mint(uint mintAmount) external returns (uint);
    function redeem(uint redeemTokens) external returns (uint);
    function exchangeRateStored() external view returns (uint);
    function redeemUnderlying(uint256 redeemAmount) external returns (uint256);
    function exchangeRateCurrent() external returns (uint);
    function decimals() external view returns (uint8);
}