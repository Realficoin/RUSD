// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./interfaces/ITreasury.sol";
import {IRUSD} from "./interfaces/IRUSD.sol";

import {IAccessManager} from "./interfaces/IAccessManager.sol";
import {AccessRoles} from "./access/AccessRoles.sol";
import {IMarket} from "./interfaces/IMarket.sol";

contract Treasury is 
    Initializable,
    OwnableUpgradeable,
    ITreasury,
    ReentrancyGuardUpgradeable,
    PausableUpgradeable,
    UUPSUpgradeable
{
    using SafeERC20 for IERC20;

    address public usdt;
    address public rusd;
    IAccessManager public accessManager;
    address public sRUSDVault; // sRUSDVault contract address
    address public market; // Market contract address

    struct PendingRedeem {
        uint256 assets;
        uint256 shares;
        address receiver;
        uint256 readyAt;
        address asset; // The asset address (RUSD for sRUSDVault)
    }
    mapping(address => PendingRedeem) public rusdPendingRedeems;
    mapping(address => PendingRedeem) public sRusdPendingRedeems;

    event AssetDeposited(address indexed user, address indexed asset, uint256 amount);
    event AssetWithdraw(address indexed user, address indexed asset, uint256 amount);
    event RedeemRecorded(address indexed owner, uint256 assets, uint256 shares, address receiver, uint256 readyAt);
    event RedeemClaimed(address indexed caller, address indexed owner, address indexed receiver, uint256 assets, uint256 shares);

    error AssetNotSupported(address asset);
    error ZeroAmount();
    error InsufficientBalance();
    error InvalidAddress();
    error Unauthorized();
    error AccessManagerNotSet();
    error RedeemCooldownNotPassed(address owner, uint256 current, uint256 readyAt);
    error NoPendingRedeem(address owner);
    error PendingRedeemExists(address owner);
    error AddressBlacklisted(address account);


    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers(); 
    }

    function initialize(address _usdt, address _rusd, address _owner, address _accessManager)
        external
        initializer
    {
        if (_usdt == address(0) || _rusd == address(0) || _owner == address(0) || _accessManager == address(0)) {
            revert InvalidAddress();
        }

        __Ownable_init(_owner);
        __ReentrancyGuard_init();
        __Pausable_init();
        __UUPSUpgradeable_init();

        usdt = _usdt;
        rusd = _rusd;
        accessManager = IAccessManager(_accessManager);
    }

    function setSRUSDVault(address _sRUSDVault) external onlyOwner {
        if (_sRUSDVault == address(0)) revert InvalidAddress();
        sRUSDVault = _sRUSDVault;
    }

    function setMarket(address _market) external onlyOwner {
        if (_market == address(0)) revert InvalidAddress();
        market = _market;
    }

    function setAccessManager(address manager) external onlyOwner {
        require(manager != address(0), "manager zero");
        accessManager = IAccessManager(manager);
    }

    function _authorizeUpgrade(address newImplementation)
        internal
        override
        onlyOwner
    {}


    modifier onlyTreasuryRole() {
        if (address(accessManager) == address(0)) revert AccessManagerNotSet();
        if (!accessManager.hasRole(AccessRoles.TREASURY_ROLE, msg.sender)) revert Unauthorized();
        _;
    }

    modifier onlySRUSDVault() {
        if (msg.sender != sRUSDVault) revert Unauthorized();
        _;
    }

    modifier onlyMarket() {
        if (msg.sender != market) revert Unauthorized();
        _;
    }

    function transferERC20(address tokenAddress, address recipientAddress, uint256 amount)
        external
        override
        onlyTreasuryRole
        nonReentrant
    {
       // Transfer the tokens from the contract to the target address
        SafeERC20.safeTransfer(IERC20(tokenAddress), recipientAddress, amount);
    }

    function getUSDTAddress() external view override returns (address) {
        return usdt;
    }

    function getRUSDAddress() external view override returns (address) {
        return rusd;
    }

    function pause() external onlyOwner {
        _pause();
    }

    function unpause() external onlyOwner {
        _unpause();
    }

    function updateUSDTAddress(address _newUsdt) external onlyOwner {
        if (_newUsdt == address(0)) revert InvalidAddress();
        usdt = _newUsdt;
    }

    function updateRUSDAddress(address _newRusd) external onlyOwner {
        if (_newRusd == address(0)) revert InvalidAddress();
        rusd = _newRusd;
    }

    // =====================================
    //            Redeem Management
    // =====================================

    /// @notice Records a pending redeem from sRUSDVault
    /// @param owner The owner of the redeem request
    /// @param assets The amount of assets to be claimed
    /// @param shares The amount of shares redeemed
    /// @param receiver The address to receive the assets
    /// @param readyAt The timestamp when the redeem can be claimed
    function recordPendingRedeem(
        address owner,
        uint256 assets,
        uint256 shares,
        address receiver,
        uint256 readyAt
    ) external override onlySRUSDVault {
        if (sRusdPendingRedeems[owner].assets != 0) revert PendingRedeemExists(owner);
        sRusdPendingRedeems[owner] = PendingRedeem({
            assets: assets,
            shares: shares,
            receiver: receiver,
            readyAt: readyAt,
            asset: rusd // sRUSDVault's underlying asset is RUSD
        });
        emit RedeemRecorded(owner, assets, shares, receiver, readyAt);
    }

    /// @notice Records a pending redeem from Market
    /// @param owner The owner of the redeem request
    /// @param asset The asset address to be claimed
    /// @param amount The amount of assets to be claimed
    /// @param rusdAmount The amount of RUSD burned
    /// @param receiver The address to receive the assets
    /// @param readyAt The timestamp when the redeem can be claimed
    function recordPendingRedeemFromMarket(
        address owner,
        address asset,
        uint256 amount,
        uint256 rusdAmount,
        address receiver,
        uint256 readyAt
    ) external onlyMarket {
        if (rusdPendingRedeems[owner].assets != 0) revert PendingRedeemExists(owner);
        rusdPendingRedeems[owner] = PendingRedeem({
            assets: amount,
            shares: rusdAmount, // Use shares field to store rusdAmount for Market redeems
            receiver: receiver,
            readyAt: readyAt,
            asset: asset
        });
        emit RedeemRecorded(owner, amount, rusdAmount, receiver, readyAt);
    }

    /// @notice Claims a pending redeem after cooldown period
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRedeem(address owner) external override nonReentrant whenNotPaused returns (uint256) {
        PendingRedeem memory p = _claimPendingRedeem(sRusdPendingRedeems, owner, false);
        _transferPendingAssets(p);
        emit RedeemClaimed(msg.sender, owner, p.receiver, p.assets, p.shares);
        return p.assets;
    }

    /// @notice Claims a pending sRUSD redeem with owner permission (bypasses cooldown)
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRedeemWithOwner(address owner) external override onlyOwner nonReentrant returns (uint256) {
        PendingRedeem memory p = _claimPendingRedeem(sRusdPendingRedeems, owner, true);
        _transferPendingAssets(p);
        emit RedeemClaimed(msg.sender, owner, p.receiver, p.assets, p.shares);
        return p.assets;
    }

    /// @notice Claims a pending RUSD redeem after cooldown period
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRusdRedeem(address owner) external override nonReentrant whenNotPaused returns (uint256) {
        PendingRedeem memory p = _claimPendingRedeem(rusdPendingRedeems, owner, false);
        _transferPendingAssets(p);
        emit RedeemClaimed(msg.sender, owner, p.receiver, p.assets, p.shares);
        return p.assets;
    }

    /// @notice Claims a pending RUSD redeem with owner permission (bypasses cooldown)
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRusdRedeemWithOwner(address owner) external override onlyOwner nonReentrant returns (uint256) {
        PendingRedeem memory p = _claimPendingRedeem(rusdPendingRedeems, owner, true);
        _transferPendingAssets(p);
        emit RedeemClaimed(msg.sender, owner, p.receiver, p.assets, p.shares);
        return p.assets;
    }

    function _checkBlacklist(address owner, address receiver) private view {
        // Check blacklist only if market is set and it's a RUSD redeem
        if (market != address(0)) {
            IMarket marketContract = IMarket(market);
            if (marketContract.blacklist(owner)) {
                revert AddressBlacklisted(owner);
            }
            if (receiver != address(0) && marketContract.blacklist(receiver)) {
                revert AddressBlacklisted(receiver);
            }
        }
    }

    function _claimPendingRedeem(
        mapping(address => PendingRedeem) storage pending,
        address owner,
        bool skipCooldown
    ) private returns (PendingRedeem memory p) {
        p = pending[owner];
        if (p.assets == 0) revert NoPendingRedeem(owner);
        
        // Check blacklist before allowing claim
        _checkBlacklist(owner, p.receiver);
        
        if (!skipCooldown && block.timestamp < p.readyAt) {
            revert RedeemCooldownNotPassed(owner, block.timestamp, p.readyAt);
        }
        delete pending[owner];
        return p;
    }

    function _transferPendingAssets(PendingRedeem memory p) private {
        address assetAddress = p.asset != address(0) ? p.asset : usdt; // Default to usdt for backward compatibility
        SafeERC20.safeTransfer(IERC20(assetAddress), p.receiver, p.assets);
    }

    uint256[48] private __gap;
}
