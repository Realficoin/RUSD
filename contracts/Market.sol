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
    uint256 public minRedeemDelay;
    uint256 public redeemFeeBps; // Fee for RUSD to USDT conversion (in basis points)
    address public redeemFeeRecipient; // Address to receive redeem fees
    uint256 private constant BPS_DENOMINATOR = 10_000;
    
    // Blacklist management
    mapping(address => bool) public blacklist;


    error AssetNotActive(address asset);
    error InsufficientBalance();
    error ExceedMaxSupply(address asset, uint256 amount, uint256 maxSupply);
    error InvalidZeroAddress();
    error AccessManagerNotSet();
    error Unauthorized();
    error PendingRedeemExists(address owner);
    error InvalidFeeBps(uint256 bps);
    error AddressBlacklisted(address account);

    event Mint(address indexed user, address indexed asset, uint256 amount, uint256 rusdAmount);
    event RedeemPending(address indexed user, address indexed asset, uint256 amount, uint256 rusdAmount, uint256 readyAt);
    event BlacklistAdded(address indexed account);
    event BlacklistRemoved(address indexed account);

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
        minRedeemDelay = 0;
        redeemFeeBps = 1; // 0.01% = 1 basis point
        redeemFeeRecipient = _owner;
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
        address rusd = treasury.getRUSDAddress();
        if (!assetCfg.isActive) revert AssetNotActive(asset);
        
        IVault vault = config.getVault(asset);
        IERC20(asset).safeTransferFrom(msg.sender, address(this), amount);
        IERC20(asset).approve(address(vault), amount);
        vault.deposit(amount);
       
        IRUSD(rusd).mint(amount, msg.sender);
        emit Mint(msg.sender, asset, amount, amount);
    }

    /**
     * @notice Redeem RUSD by withdrawing assets from vault with proportional withdrawal
     * @param asset Address of the asset to withdraw
     * @param amount Amount of assets to withdraw
     * @dev Creates a pending redeem that requires a cooldown period before claiming
     * @dev Receiver defaults to msg.sender
     */
    function redeem(address asset, uint256 amount) public {
        redeem(asset, amount, msg.sender);
    }

    /**
     * @notice Redeem RUSD by withdrawing assets from vault with proportional withdrawal
     * @param asset Address of the asset to withdraw
     * @param amount Amount of assets to withdraw
     * @param receiver Address to receive the assets after the pending period
     * @dev Creates a pending redeem that requires a cooldown period before claiming
     * @dev Deducts a fee (0.01% by default) for RUSD to USDT conversion
     */
    function redeem(address asset, uint256 amount, address receiver) public {
        // Check if sender is blacklisted
        if (blacklist[msg.sender]) revert AddressBlacklisted(msg.sender);
        // Check if receiver is blacklisted
        if (blacklist[receiver]) revert AddressBlacklisted(receiver);
        
        // Check if there's already a pending redeem in Treasury
        (uint256 pendingAssets, , , , ) = treasury.rusdPendingRedeems(msg.sender);
        if (pendingAssets != 0) revert PendingRedeemExists(msg.sender);
        
        IConfig.AssetConfig memory assetCfg = config.getAssetConfigs(asset);
        if (!assetCfg.isActive) revert AssetNotActive(asset);

        address rusd = treasury.getRUSDAddress();
        if (IRUSD(rusd).balanceOf(msg.sender) < amount) revert InsufficientBalance();
        
        // Burn RUSD immediately
        IRUSD(rusd).burn(amount, msg.sender);
        
        // Withdraw assets from vault
        IVault vault = config.getVault(asset);
        uint256 actualAmount = vault.withdraw(amount);
        
        // Calculate and deduct redeem fee (RUSD to USDT conversion fee)
        uint256 feeAssetAmount = 0;
        uint256 actualAmountAfterFee = actualAmount;
        if (redeemFeeBps > 0 && redeemFeeRecipient != address(0)) {
            feeAssetAmount = (actualAmount * redeemFeeBps) / BPS_DENOMINATOR;
            actualAmountAfterFee = actualAmount - feeAssetAmount;
            
            // Transfer fee in asset to recipient
            IERC20(asset).safeTransfer(redeemFeeRecipient, feeAssetAmount);
        }
        
        // Transfer remaining assets to Treasury
        IERC20(asset).safeTransfer(address(treasury), actualAmountAfterFee);
        
        // Record pending redeem in Treasury
        uint256 readyAt = block.timestamp + (minRedeemDelay == 0 ? 1 hours : minRedeemDelay);
        treasury.recordPendingRedeemFromMarket(msg.sender, asset, actualAmountAfterFee, amount, receiver, readyAt);
        
        emit RedeemPending(msg.sender, asset, actualAmountAfterFee, amount, readyAt);
    }

    /**
     * @notice Claim pending redeem after cooldown period
     * @param owner Address that initiated the redeem
     * @dev Delegates to Treasury to claim the redeem
     */
    function claimRedeem(address owner) public {
        // Delegate to Treasury
        treasury.claimRusdRedeem(owner);
    }

    function claimRedeemWithOwner(address owner) public onlyOwner {
        // Delegate to Treasury
        treasury.claimRusdRedeemWithOwner(owner);
    }

    /**
     * @notice Set the minimum redeem delay time
     * @param delay Delay time in seconds (0 means default 1 week)
     */
    function setMinRedeemDelay(uint256 delay) external onlyOwner {
        minRedeemDelay = delay;
    }

    /**
     * @notice Set the redeem fee for RUSD to USDT conversion
     * @param bps Fee in basis points (1 bps = 0.01%)
     * @param recipient Address to receive the redeem fees
     */
    function setRedeemFee(uint256 bps, address recipient) external onlyOwner {
        if (bps > BPS_DENOMINATOR) revert InvalidFeeBps(bps);
        if (recipient == address(0)) revert InvalidZeroAddress();
        redeemFeeBps = bps;
        redeemFeeRecipient = recipient;
    }

    /**
     * @notice Add an address to the blacklist
     * @param account Address to add to blacklist
     * @dev Only owner can call this function
     */
    function addToBlacklist(address account) external onlyOwner {
        if (account == address(0)) revert InvalidZeroAddress();
        if (blacklist[account]) return; // Already blacklisted, skip
        blacklist[account] = true;
        emit BlacklistAdded(account);
    }

    /**
     * @notice Remove an address from the blacklist
     * @param account Address to remove from blacklist
     * @dev Only owner can call this function
     */
    function removeFromBlacklist(address account) external onlyOwner {
        if (account == address(0)) revert InvalidZeroAddress();
        if (!blacklist[account]) return; // Not blacklisted, skip
        blacklist[account] = false;
        emit BlacklistRemoved(account);
    }


    function withdrawRUSD(uint256 assets)public onlyVaultRole {
        address asset=treasury.getUSDTAddress();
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

    /// @notice Returns pending redeem information from Treasury
    /// @param owner The owner address
    /// @return assets The amount of assets to be claimed
    /// @return shares The amount of RUSD burned (stored in shares field)
    /// @return receiver The address to receive the assets
    /// @return readyAt The timestamp when the redeem can be claimed
    /// @return asset The asset address
    function pendingRedeems(address owner) external view returns (
        uint256 assets,
        uint256 shares,
        address receiver,
        uint256 readyAt,
        address asset
    ) {
        return treasury.rusdPendingRedeems(owner);
    }

    uint256[50] private __gap;
}
