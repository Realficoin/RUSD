// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ERC20Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {SafeERC20, IERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";
import {IConfig} from "./interfaces/IConfig.sol";
import {ITreasury} from "./interfaces/ITreasury.sol";
import {IVault} from "./interfaces/IVault.sol";
import {IMarket} from "./interfaces/IMarket.sol";

contract sRUSDVault is ERC20Upgradeable, OwnableUpgradeable, UUPSUpgradeable {
    using SafeERC20 for IERC20;
    using Math for uint256;

    IERC20 private _underlyingAsset;
    uint8 private _underlyingDecimals;
    IConfig private _config;
    IMarket private _market;
    uint256 public minRedeemDelay;
    mapping(address => uint256) public lastDepositAt;

    event Deposit(address indexed caller, address indexed receiver, uint256 assets, uint256 shares);
    event Withdraw(address indexed caller, address indexed receiver, address indexed owner, uint256 assets, uint256 shares);

    error InsufficientBalance();
    error AssetNotSupported(address asset);
    error ExceededMaxDeposit(address receiver, uint256 assets, uint256 maxAssets);
    error ExceededMaxMint(address receiver, uint256 shares, uint256 maxShares);
    error ExceededMaxWithdraw(address owner, uint256 assets, uint256 maxAssets);
    error ExceededMaxRedeem(address owner, uint256 shares, uint256 maxShares);
    error RedeemCooldownNotPassed(address owner, uint256 current, uint256 readyAt);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }


    function initialize(address rusdAddress, address configAddress, address marketAddress, address owner_) external initializer {
        __ERC20_init("Staked RUSD", "sRUSD");
        __Ownable_init(owner_);
        __UUPSUpgradeable_init();

        _underlyingAsset = IERC20(rusdAddress);
        _config = IConfig(configAddress);
        _market=IMarket(marketAddress);
        minRedeemDelay = 0;

        (bool ok, uint8 dec) = _tryGetAssetDecimals(_underlyingAsset);
        _underlyingDecimals = ok ? dec : 18;
    }

    // =====================================
    //            View Functions
    // =====================================

    function asset() public view virtual returns (address) {
        return address(_underlyingAsset);
    }

    function decimals() public view virtual override returns (uint8) {
        return _underlyingDecimals + _decimalsOffset();
    }

    function _tryGetAssetDecimals(IERC20 asset_) private view returns (bool ok, uint8 assetDecimals) {
        (bool success, bytes memory encodedDecimals) = address(asset_).staticcall(
            abi.encodeWithSignature("decimals()")
        );
        if (success && encodedDecimals.length >= 32) {
            uint256 returnedDecimals = abi.decode(encodedDecimals, (uint256));
            if (returnedDecimals <= type(uint8).max) return (true, uint8(returnedDecimals));
        }
        return (false, 0);
    }

    function totalAssets() public view virtual returns (uint256) {
        uint256 assetsTotal = _market.totalAssets();
        uint256 totalRusd=_underlyingAsset.totalSupply();
        if (totalRusd >= assetsTotal) {
            return 0;
        }
        return assetsTotal-totalRusd;
    }

    // =====================================
    //            ERC4626-like logic
    // =====================================

    function convertToShares(uint256 assets) public view virtual returns (uint256) {
        return _convertToShares(assets, Math.Rounding.Floor);
    }

    function convertToAssets(uint256 shares) public view virtual returns (uint256) {
        return _convertToAssets(shares, Math.Rounding.Floor);
    }

    function _convertToShares(uint256 assets, Math.Rounding rounding) internal view virtual returns (uint256) {
            uint256 supply = totalSupply();
            uint256 assetsTotal = totalAssets();
            if (supply == 0 || assetsTotal == 0) {
                 return assets;
            }

        return Math.mulDiv(assets, supply, assetsTotal, rounding);
    }

    function _convertToAssets(uint256 shares, Math.Rounding rounding) internal view virtual returns (uint256) {
         uint256 supply = totalSupply();
         uint256 assetsTotal = totalAssets();
        if (supply == 0 || assetsTotal == 0) {
            return shares;
        }
        return Math.mulDiv(shares, assetsTotal, supply, rounding);
    }

    // =====================================
    //            Deposit / Withdraw
    // =====================================

    function deposit(uint256 assets,address receiver) public  returns (uint256) {
        uint256 shares = _convertToShares(assets, Math.Rounding.Floor);
        _deposit(_msgSender(), receiver, assets, shares);

        lastDepositAt[receiver] = block.timestamp;
        return shares;
    }

    function redeem(uint256 shares, address receiver, address owner) public  returns (uint256) {
        uint256 last = lastDepositAt[owner];
        uint256 readyAt = last + minRedeemDelay;
        if (block.timestamp < readyAt) revert RedeemCooldownNotPassed(owner, block.timestamp, readyAt);

        uint256 assets = _convertToAssets(shares, Math.Rounding.Floor);
        _withdraw(_msgSender(), receiver, owner, assets, shares);

        return assets;
    }

    function _deposit(address caller, address receiver, uint256 assets, uint256 shares) internal virtual {
        _underlyingAsset.safeTransferFrom(caller, address(this), assets);
        _mint(receiver, shares);
        emit Deposit(caller, receiver, assets, shares);
    }

    function _withdraw(address caller, address receiver, address owner, uint256 assets,  uint256 shares) internal virtual {
        if (caller != owner) _spendAllowance(owner, caller, shares);
        _burn(owner, shares);
        uint256 assetBalance = IERC20(asset()).balanceOf(address(this));
        if (assetBalance < assets) {
            uint256 beforeAmount = _underlyingAsset.balanceOf(address(this));
            _market.withdrawRUSD(assets);
            uint256 afterAmount = _underlyingAsset.balanceOf(address(this));
            if (afterAmount < beforeAmount + assets) revert InsufficientBalance();
        }
        _underlyingAsset.safeTransfer(receiver, assets);
        emit Withdraw(caller, receiver, owner, assets, shares);
    }

    function _decimalsOffset() internal pure virtual returns (uint8) {
        return 0;
    }


    function setMinRedeemDelay(uint256 delay) external onlyOwner {
        minRedeemDelay = delay;
    }

    // =====================================
    //            UUPS Upgrade
    // =====================================

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}



    /// Upgrade
    uint256[50] private __gap;
}
