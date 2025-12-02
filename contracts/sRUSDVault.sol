// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ERC20Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {SafeERC20, IERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";
import {IConfig} from "./interfaces/IConfig.sol";
import {IVault} from "./interfaces/IVault.sol";
import {IMarket} from "./interfaces/IMarket.sol";
import {ITreasury} from "./interfaces/ITreasury.sol";

contract sRUSDVault is ERC20Upgradeable, OwnableUpgradeable, UUPSUpgradeable {
    using SafeERC20 for IERC20;
    using Math for uint256;

    uint256 private constant BPS_DENOMINATOR = 10_000;

    IERC20 private _underlyingAsset;
    uint8 private _underlyingDecimals;
    IConfig private _config;
    IMarket private _market;
    ITreasury private _treasury;
    uint256 public minRedeemDelay;
    uint256 public redeemFeeBps; // Fee for sRUSD to RUSD conversion (in basis points)
    address public redeemFeeRecipient; // Address to receive redeem fees
    uint256 public performanceFeeBps; // Performance fee in basis points (20% = 2000 bps)
    address public performanceFeeRecipient; // Address to receive performance fees

    event Deposit(address indexed caller, address indexed receiver, uint256 assets, uint256 shares);
    event RedeemPending(address indexed user, uint256 shares, uint256 assets, address receiver, uint256 readyAt);
    event PerformanceFeeCollected(address indexed recipient, uint256 amount);

    error InsufficientBalance();
    error AssetNotSupported(address asset);
    error ExceededMaxDeposit(address receiver, uint256 assets, uint256 maxAssets);
    error ExceededMaxMint(address receiver, uint256 shares, uint256 maxShares);
    error ExceededMaxWithdraw(address owner, uint256 assets, uint256 maxAssets);
    error ExceededMaxRedeem(address owner, uint256 shares, uint256 maxShares);
    error PendingRedeemExists(address owner);
    error InvalidFeeBps(uint256 bps);
    error FeeRecipientNotSet();
    error InvalidZeroAddress();
    error AddressBlacklisted(address account);
    error ExceedMaxSupply(uint256 shares, uint256 maxSupply);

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
        _treasury = _config.getTreasury();
        minRedeemDelay = 0;
        redeemFeeBps = 1; // 0.01% = 1 basis point
        redeemFeeRecipient = owner_;
        performanceFeeBps = 2000; // 20% = 2000 basis points
        performanceFeeRecipient = owner_;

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
        uint256 totalRusd = _underlyingAsset.totalSupply();
        uint256 equity = 0;
        if (assetsTotal > totalRusd) {
            equity = assetsTotal - totalRusd;
            // Apply performance fee: only 80% of equity is reflected in sRUSD price
            // This makes sRUSD price growth lower than underlying yield
            if (performanceFeeBps > 0) {
                uint256 performanceFeeOnEquity = (equity * performanceFeeBps) / BPS_DENOMINATOR;
                equity = equity - performanceFeeOnEquity;
            }
        }
        return _underlyingAsset.balanceOf(address(this)) + equity;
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

    function deposit(uint256 assets, address receiver) public  returns (uint256) {
        uint256 shares = _convertToShares(assets, Math.Rounding.Floor);
        
        // Check maxSupply for deposited RUSD from Config (using RUSD address as key)
        // Will revert if RUSD is not supported in Config
        address rusdAddress = address(_underlyingAsset);
        IConfig.AssetConfig memory assetCfg = _config.getAssetConfigs(rusdAddress);
        if (assetCfg.maxSupply > 0) {
            uint256 currentAssets = totalAssets();
            if (currentAssets + assets > assetCfg.maxSupply) {
                revert ExceedMaxSupply(assets, assetCfg.maxSupply);
            }
        }
        
        _deposit(_msgSender(), receiver, assets, shares);

        return shares;
    }

    function redeem(uint256 shares, address receiver, address owner) public returns (uint256) {
        // Check if sender is blacklisted
        if (_market.blacklist(owner)) revert AddressBlacklisted(owner);
        // Check if receiver is blacklisted
        if (_market.blacklist(receiver)) revert AddressBlacklisted(receiver);
        
        // Check if there's already a pending redeem in Treasury
        (uint256 pendingAssets, , , , ) = _treasury.sRusdPendingRedeems(owner);
        if (pendingAssets != 0) revert PendingRedeemExists(owner);
        
        if (_msgSender() != owner) _spendAllowance(owner, _msgSender(), shares);
        
        // Calculate assets user should receive (after performance fee is reflected in price)
        uint256 assets = _convertToAssets(shares, Math.Rounding.Floor);
        
        // Calculate actual assets value (before performance fee deduction)
        // This represents the real value including full yield
        // Must calculate before burning shares to use correct totalSupply
        uint256 actualAssetsTotal = _getActualAssetsTotal();
        uint256 actualAssets = 0;
        uint256 supply = totalSupply();
        if (supply > 0 && actualAssetsTotal > 0) {
            actualAssets = Math.mulDiv(shares, actualAssetsTotal, supply, Math.Rounding.Floor);
        } else {
            actualAssets = shares; // Fallback for edge case
        }
        
        // Burn shares
        _burn(owner, shares);
        
        // Calculate performance fee: difference between actual assets and user-receivable assets
        // This represents 20% of the yield portion
        uint256 performanceFeeAmount = 0;
        if (actualAssets > assets && performanceFeeBps > 0 && performanceFeeRecipient != address(0)) {
            performanceFeeAmount = actualAssets - assets;
        }
        
        // Calculate redeem fee (sRUSD to RUSD conversion fee) on assets after performance fee
        uint256 redeemFeeAmount = 0;
        uint256 assetsAfterAllFees = assets;
        if (redeemFeeBps > 0 && redeemFeeRecipient != address(0)) {
            redeemFeeAmount = (assets * redeemFeeBps) / BPS_DENOMINATOR;
            assetsAfterAllFees = assets - redeemFeeAmount;
        }
        
        // Calculate total assets needed to withdraw (actual assets including performance fee)
        uint256 totalAssetsToWithdraw = assets + performanceFeeAmount;
        
        // Withdraw assets from market if needed
        uint256 assetBalance = IERC20(asset()).balanceOf(address(this));
        if (assetBalance < totalAssetsToWithdraw) {
            uint256 beforeAmount = _underlyingAsset.balanceOf(address(this));
            _market.withdrawRUSD(totalAssetsToWithdraw);
            uint256 afterAmount = _underlyingAsset.balanceOf(address(this));
            if (afterAmount < beforeAmount + totalAssetsToWithdraw) revert InsufficientBalance();
        }
        
        // Transfer performance fee to recipient if applicable
        if (performanceFeeAmount > 0 && performanceFeeRecipient != address(0)) {
            _underlyingAsset.safeTransfer(performanceFeeRecipient, performanceFeeAmount);
            emit PerformanceFeeCollected(performanceFeeRecipient, performanceFeeAmount);
        }
        
        // Transfer redeem fee to recipient if applicable
        if (redeemFeeAmount > 0 && redeemFeeRecipient != address(0)) {
            _underlyingAsset.safeTransfer(redeemFeeRecipient, redeemFeeAmount);
        }
        
        // Transfer assets to Treasury (after all fees)
        _underlyingAsset.safeTransfer(address(_treasury), assetsAfterAllFees);
        
        // Record pending redeem in Treasury
        uint256 readyAt = block.timestamp + (minRedeemDelay == 0 ? 1 hours : minRedeemDelay);
        _treasury.recordPendingRedeem(owner, assetsAfterAllFees, shares, receiver, readyAt);
        
        emit RedeemPending(msg.sender, shares, assetsAfterAllFees, receiver, readyAt);
        return assetsAfterAllFees;
    }
    
    /**
     * @notice Get actual total assets without performance fee deduction
     * @return Actual total assets including full yield
     */
    function _getActualAssetsTotal() internal view returns (uint256) {
        uint256 assetsTotal = _market.totalAssets();
        uint256 totalRusd = _underlyingAsset.totalSupply();
        uint256 equity = 0;
        if (assetsTotal > totalRusd) {
            equity = assetsTotal - totalRusd;
        }
        return _underlyingAsset.balanceOf(address(this)) + equity;
    }

    function _deposit(address caller, address receiver, uint256 assets, uint256 shares) internal virtual {
        _underlyingAsset.safeTransferFrom(caller, address(this), assets);
        _mint(receiver, shares);
        emit Deposit(caller, receiver, assets, shares);
    }

//    function _withdraw(address caller, address receiver, address owner, uint256 assets,  uint256 shares) internal virtual {
//        if (caller != owner) _spendAllowance(owner, caller, shares);
//        _burn(owner, shares);
//        uint256 assetBalance = IERC20(asset()).balanceOf(address(this));
//        if (assetBalance < assets) {
//            uint256 beforeAmount = _underlyingAsset.balanceOf(address(this));
//            _market.withdrawRUSD(assets);
//            uint256 afterAmount = _underlyingAsset.balanceOf(address(this));
//            if (afterAmount < beforeAmount + assets) revert InsufficientBalance();
//        }
//        _underlyingAsset.safeTransfer(receiver, assets);
//        emit Redeem(caller, receiver, owner, assets, shares);
//    }

    function claimRedeem(address owner) public returns (uint256) {
        // Delegate to Treasury
        return _treasury.claimRedeem(owner);
    }

    function claimRedeemWithOwner(address owner) public onlyOwner returns (uint256) {
        // Delegate to Treasury
        return _treasury.claimRedeemWithOwner(owner);
    }

    function _decimalsOffset() internal pure virtual returns (uint8) {
        return 0;
    }


    function setMinRedeemDelay(uint256 delay) external onlyOwner {
        minRedeemDelay = delay;
    }

    function setRedeemFee(uint256 bps, address recipient) external onlyOwner {
        if (bps > BPS_DENOMINATOR) revert InvalidFeeBps(bps);
        redeemFeeBps = bps;
        redeemFeeRecipient = recipient;
    }

    /**
     * @notice Set performance fee configuration
     * @param bps Performance fee in basis points (20% = 2000 bps)
     * @param recipient Address to receive performance fees
     */
    function setPerformanceFee(uint256 bps, address recipient) external onlyOwner {
        if (bps > BPS_DENOMINATOR) revert InvalidFeeBps(bps);
        if (recipient == address(0)) revert InvalidZeroAddress();
        performanceFeeBps = bps;
        performanceFeeRecipient = recipient;
    }

    /// @notice Returns pending redeem information from Treasury
    /// @param owner The owner address
    /// @return assets The amount of assets to be claimed
    /// @return shares The amount of shares redeemed
    /// @return receiver The address to receive the assets
    /// @return readyAt The timestamp when the redeem can be claimed
    /// @return assetAddress The asset address
    function pendingRedeems(address owner) external view returns (
        uint256 assets,
        uint256 shares,
        address receiver,
        uint256 readyAt,
        address assetAddress
    ) {
        return _treasury.sRusdPendingRedeems(owner);
    }

    // =====================================
    //            UUPS Upgrade
    // =====================================

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}



    /// Upgrade
    uint256[50] private __gap;
}
