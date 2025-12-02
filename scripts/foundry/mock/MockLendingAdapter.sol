// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ILendingAdapter} from "../../../contracts/interfaces/ILendingAdapter.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract MockLendingAdapter is ILendingAdapter {
    using SafeERC20 for IERC20;

    address public _underlying;
    uint256 public _totalAssets;

    constructor(address underlying_) {
        _underlying = underlying_;
    }

    function underlying() external view returns (address) {
        return _underlying;
    }

    function deposit(uint256 amount) external returns (uint256) {
        IERC20(_underlying).safeTransferFrom(msg.sender, address(this), amount);
        _totalAssets += amount;
        return amount;
    }

    function withdraw(uint256 amount) external returns (uint256) {
        IERC20(_underlying).safeTransfer(msg.sender, amount);
        if (amount > _totalAssets) {
            _totalAssets = 0; 
        } else {
            _totalAssets -= amount;
        }
        return amount;
    }

    function totalAssets() external view returns (uint256) {
        return _totalAssets;
    }

    function setTotalAssets(uint256 assets) external {
        _totalAssets = assets;
    }
}

