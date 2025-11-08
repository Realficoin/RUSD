// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ILendingAdapter} from "./ILendingAdapter.sol";
import {IVault} from "./IVault.sol";
import {ITreasury} from "./ITreasury.sol";



interface IConfig {

    struct AssetConfig {
        bool isActive;          // 是否激活
        uint256 maxSupply;      // 最大供应量
        uint256 minDeposit;     // 最小存款额
        uint8 riskLevel;        // 风险等级 (1-5)
        string name;            // 资产名称
    }
    
    error VaultNotExists(address asset);

    function adapters(address underlying, uint256 protocolType) external view returns (ILendingAdapter);
    
    function vaults(address asset) external view returns (IVault);

    function getSupportedAssets() external view returns (address[] memory);

    function getVault(address asset) external view returns (IVault);

    function isAssetSupported(address asset) external view returns (bool);

    function getTreasury() external view returns (ITreasury);


    function getAssetConfigs(address asset) external view returns (AssetConfig memory);


}