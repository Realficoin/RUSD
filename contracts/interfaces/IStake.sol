// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;



interface IStake {
    function balanceOf(address owner) external view returns (uint256);
    function stake(uint256 amount) external returns (uint256);
    function unstake(uint256 amount) external returns (uint256);
    function totalAssets() external view returns (uint256);
}