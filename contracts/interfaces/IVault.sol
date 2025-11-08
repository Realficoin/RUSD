pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IVault is IERC20 {
    function asset() external view returns (address);
    function totalAssets() external view returns (uint256);
    function deposit(uint256 assets, uint8 adapterId) external returns (uint256);
    function withdraw(uint256 assets, uint8 adapterId) external returns (uint256);

    // function deposit(uint256 assets, address receiver, uint8 adapterId) external returns (uint256 shares);
    // function withdraw(address receiver, address owner, uint8 adapterId) external returns (uint256 assets);
}