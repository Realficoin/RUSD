// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";



contract MockAave {
    using SafeERC20 for IERC20;
    /// @notice ERC20 underlying asset
    IERC20 public asset;
    error TransferFailed();

    constructor(address _asset) {
        asset = IERC20(_asset);
    }

    function supply(
        address asset,
        uint256 amount,
        address onBehalfOf,
        uint16 referralCode
    ) external payable{
        uint256 beforeBalance = IERC20(asset).balanceOf(address(this));
        asset.safeTransferFrom(msg.sender, address(this), amount);
        uint256 afterBalance = IERC20(asset).balanceOf(address(this));
        // check if the transfer is successful
        if (afterBalance - beforeBalance >= amount) {
            revert TransferFailed();
        }
    }

    function withdraw(
        address asset,
        uint256 amount,
        address to
    ) external returns (uint256){
        // check if the user has enough balance
        if (IERC20(asset).balanceOf(address(this)) < amount) {
            revert TransferFailed();
        }
        asset.safeTransfer(to, amount);
    }

    function balanceOf(
        address user
    ) external view returns (uint256){
        return IERC20(asset).balanceOf(address(this));
    }

}