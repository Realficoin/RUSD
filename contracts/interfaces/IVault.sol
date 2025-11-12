pragma solidity ^0.8.20;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IVault is IERC20 {
    function asset() external view returns (address);
    function totalAssets() external view returns (uint256);
    
    // Deposit and withdraw functions that distribute assets according to allocation ratios
    function deposit(uint256 assets) external returns (uint256);
    function withdraw(uint256 assets) external returns (uint256);
    
    // Allocation ratio management functions
    function setAllocationRatios(uint8[] calldata adapterIds, uint256[] calldata ratios) external;
    function rebalance() external;
    function getAllocationRatio(uint8 adapterId) external view returns (uint256);
    function getAllocationRatios() external view returns (uint8[] memory adapterIds, uint256[] memory ratios);
}