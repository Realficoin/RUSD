// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ITreasury} from "./interfaces/ITreasury.sol";
import {IConfig} from "./interfaces/IConfig.sol";
import {IRUSD} from "./interfaces/IRUSD.sol";

import {IVault} from "./interfaces/IVault.sol";

import {IAccessManager} from "./interfaces/IAccessManager.sol";
import {AccessRoles} from "./access/AccessRoles.sol";


contract Market is Initializable, OwnableUpgradeable, UUPSUpgradeable {
    using SafeERC20 for IERC20;

    ITreasury public treasury;
    IConfig public config;
    IAccessManager public accessManager;

    error AssetNotActive(address asset);
    error InsufficientBalance();
    error ExceedMaxSupply(address asset, uint256 amount, uint256 maxSupply);
    error InvalidZeroAddress();
    error AccessManagerNotSet();
    error Unauthorized();

    event Mint(address indexed user, address indexed asset, uint256 amount, uint256 rusdAmount);
    event Redeem(address indexed user, address indexed asset, uint256 amount, uint256 rusdAmount);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }


    function initialize(address _treasury, address _config, address _owner,address _accessManager) public initializer {
        if (_treasury == address(0) || _config == address(0) || _owner == address(0)) {
            revert InvalidZeroAddress();
        }

        __Ownable_init(_owner);
        __UUPSUpgradeable_init();

        treasury = ITreasury(_treasury);
        config = IConfig(_config);
        accessManager= IAccessManager(_accessManager);
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}


    modifier onlyVaultRole() {
        if (address(accessManager) == address(0)) revert AccessManagerNotSet();
        if (!accessManager.hasRole(AccessRoles.VAULT_ROLE, msg.sender)) revert Unauthorized();
        _;
    }


    function totalAssets() public view virtual returns (uint256) {
        uint256 total = 0;
        address[] memory supportedAssets = config.getSupportedAssets();
        for (uint8 i = 0; i < supportedAssets.length; i++) {
            total += config.getVault(supportedAssets[i]).totalAssets();
        }
        return total;
    }

    /**
     * @notice Mint RUSD by depositing assets into vault with proportional allocation
     * @param asset Address of the asset to deposit
     * @param amount Amount of assets to deposit
     * @dev Assets will be distributed across adapters according to allocation ratios
     */
    function mint(address asset, uint256 amount) public {
        IConfig.AssetConfig memory assetCfg = config.getAssetConfigs(asset);
        if (!assetCfg.isActive) revert AssetNotActive(asset);
        if (amount > assetCfg.maxSupply)
            revert ExceedMaxSupply(asset, amount, assetCfg.maxSupply);
        
        IVault vault = config.getVault(asset);
        IERC20(asset).safeTransferFrom(msg.sender, address(this), amount);
        IERC20(asset).approve(address(vault), amount);
        vault.deposit(amount);
        address rusd = treasury.getRUSDAddress();
        IRUSD(rusd).mint(amount, msg.sender);
        emit Mint(msg.sender, asset, amount, amount);
    }

    /**
     * @notice Redeem RUSD by withdrawing assets from vault with proportional withdrawal
     * @param asset Address of the asset to withdraw
     * @param amount Amount of assets to withdraw
     * @dev Assets will be withdrawn proportionally from all adapters
     */
    function redeem(address asset, uint256 amount) public {
        IConfig.AssetConfig memory assetCfg = config.getAssetConfigs(asset);

        if (!assetCfg.isActive) revert AssetNotActive(asset);

        address rusd = treasury.getRUSDAddress();
        if (IRUSD(rusd).balanceOf(msg.sender) < amount) revert InsufficientBalance();
        IRUSD(rusd).burn(amount, msg.sender);
        IVault vault = config.getVault(asset);
        vault.withdraw(amount);
        IERC20(asset).safeTransfer(msg.sender, amount);
        emit Redeem(msg.sender, asset, amount, amount);
    }


    function withdrawRUSD(uint256 assets)public onlyVaultRole {
        address asset=treasury.getRUSDAddress();
        IConfig.AssetConfig memory assetCfg = config.getAssetConfigs(asset);
        if (!assetCfg.isActive) revert AssetNotActive(asset);
        uint256 beforeAmount=IERC20(address(asset)).balanceOf(address(this));
        IVault vault = config.getVault(asset);
        vault.withdraw(assets);
        uint256 afterAmount=IERC20(address(asset)).balanceOf(address(this));
        if (afterAmount < beforeAmount) revert InsufficientBalance();
        uint256 amount=afterAmount-beforeAmount;

        //mint RUSD
        IERC20(asset).approve(address(vault), amount);
        vault.deposit(amount);
        address rusd = treasury.getRUSDAddress();
        IRUSD(rusd).mint(amount, msg.sender);
        emit Mint(msg.sender, asset, amount, amount);
    }

    uint256[50] private __gap;
}
