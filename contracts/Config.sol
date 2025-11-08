// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ILendingAdapter} from "./interfaces/ILendingAdapter.sol";
import {IVault} from "./interfaces/IVault.sol";
import {ITreasury} from "./interfaces/ITreasury.sol";

contract Config is 
    Initializable, 
    OwnableUpgradeable, 
    ReentrancyGuardUpgradeable, 
    UUPSUpgradeable
{
    using SafeERC20 for IERC20;

    ITreasury public treasury;

    // 底层资产 => 协议类型 => 适配器
    mapping(address underlying => mapping(uint256 protocol_type => ILendingAdapter adapter)) public adapters;
        
    // 币种 => Vault合约映射
    mapping(address asset => IVault vault) public vaults;
    
    // 支持的资产列表
    address[] public supportedAssets;

    mapping(address asset => bool isSupport) public isSupport;

    address public rusd;
    
    struct AssetConfig {
        bool isActive;          
        uint256 maxSupply;      
        uint256 minDeposit;     
        uint8 riskLevel;        
        string name;            
    }
    
    mapping(address asset => AssetConfig config) public assetConfigs;
    
    // 事件 
    event VaultAdded(address indexed asset, address indexed vault);
    event VaultRemoved(address indexed asset);
    event AssetConfigUpdated(address indexed asset, AssetConfig config);
    event AdapterRegistered(address indexed underlying,uint256 indexed protocolType, address indexed adapter);
    event AdapterRemoved(address indexed underlying,uint256 indexed protocolType);

    error AssetNotSupported(address asset);
    error ZeroAddress();
    error VaultAlreadyExists(address asset);
    error VaultNotExists(address asset);
    error AssetNotActive(address asset);
    error BelowMinimumDeposit(address asset, uint256 amount, uint256 minDeposit);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers(); 
    }

    function initialize(address _treasury, address _owner) external initializer {
        if (_treasury == address(0) || _owner == address(0)) revert ZeroAddress();

        __Ownable_init(_owner);
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();

        treasury = ITreasury(_treasury);
    }

    /// @notice 仅 owner 可授权升级逻辑合约
    function _authorizeUpgrade(address newImplementation)
        internal
        override
        onlyOwner
    {}

    function addVault(address asset, address vault, AssetConfig memory config) external onlyOwner {
        if (asset == address(0) || vault == address(0)) revert ZeroAddress();
        if (address(vaults[asset]) != address(0)) revert VaultAlreadyExists(asset);

        assetConfigs[asset] = config;
        vaults[asset] = IVault(vault);
        supportedAssets.push(asset);
        isSupport[asset] = true;
        
        emit VaultAdded(asset, vault);
        emit AssetConfigUpdated(asset, config);
    }

    function getTreasury() external view returns (ITreasury) {
        return treasury;
    }

    function removeVault(address asset) external onlyOwner {
        if (address(vaults[asset]) == address(0)) revert VaultNotExists(asset);

        delete vaults[asset];
        delete assetConfigs[asset];

        for (uint i = 0; i < supportedAssets.length; i++) {
            if (supportedAssets[i] == asset) {
                supportedAssets[i] = supportedAssets[supportedAssets.length - 1];
                supportedAssets.pop();
                break;
            }
        }
        isSupport[asset] = false;
        emit VaultRemoved(asset);
    }

    function getVault(address asset) external view returns (IVault) {
        return vaults[asset];
    }

    function updateAssetConfig(address asset, AssetConfig memory config) external onlyOwner {
        if (address(vaults[asset]) == address(0)) revert VaultNotExists(asset);
        assetConfigs[asset] = config;
        emit AssetConfigUpdated(asset, config);
    }

    function registerAdapter(
        address underlying,
        uint256 protocolType,
        address adapter
    ) external onlyOwner {
        if (adapter == address(0)) revert ZeroAddress();
        if (address(vaults[underlying]) == address(0)) revert AssetNotSupported(underlying);

        adapters[underlying][protocolType] = ILendingAdapter(adapter);
        emit AdapterRegistered(underlying, protocolType, adapter);
    }

    function removeAdapter(address underlying, uint256 protocolType) external onlyOwner {
        delete adapters[underlying][protocolType];
        emit AdapterRemoved(underlying, protocolType);
    }

    function getSupportedAssets() external view returns (address[] memory) {
        return supportedAssets;
    }

    function isAssetSupported(address asset) external view returns (bool) {
        return isSupport[asset];
    }

    function getAdapter(address underlying, uint256 protocolType) external view returns (ILendingAdapter) {
        return adapters[underlying][protocolType];
    }

    function pauseAsset(address asset) external onlyOwner {
        assetConfigs[asset].isActive = false;
        emit AssetConfigUpdated(asset, assetConfigs[asset]);
    }

    function unpauseAsset(address asset) external onlyOwner {
        assetConfigs[asset].isActive = true;
        emit AssetConfigUpdated(asset, assetConfigs[asset]);
    }

    function getAssetConfigs(address asset) external view returns (AssetConfig memory) {
        if (address(vaults[asset]) == address(0)) revert VaultNotExists(asset);
        return assetConfigs[asset];
    }

    uint256[50] private __gap;
}
