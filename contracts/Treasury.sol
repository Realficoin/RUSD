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

    event AssetDeposited(address indexed user, address indexed asset, uint256 amount);
    event AssetWithdraw(address indexed user, address indexed asset, uint256 amount);


    error AssetNotSupported(address asset);
    error ZeroAmount();
    error InsufficientBalance();
    error InvalidAddress();
    error Unauthorized();
    error AccessManagerNotSet();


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

    function transferERC20(address tokenAddress, address recipientAddress, uint256 amount)
        external
        override
        onlyTreasuryRole
        nonReentrant
    {
       // Transfer the tokens from the contract to the target address
        SafeERC20.safeTransfer(IERC20(tokenAddress), recipientAddress, amount);
    }

    function exchangeToRUSD(uint256 amount) external nonReentrant onlyTreasuryRole {
        if (usdt == address(0)) revert AssetNotSupported(usdt);
        if (amount == 0) revert ZeroAmount();
        SafeERC20.safeTransferFrom(IERC20(usdt), msg.sender, address(this), amount);
        uint256 rusdAmount = amount;
        IRUSD(rusd).mint(rusdAmount,msg.sender);
        emit AssetDeposited(msg.sender, usdt, amount);
    }

    function exchangeToAsset(uint256 amount) external nonReentrant onlyTreasuryRole {
        if (usdt == address(0)) revert AssetNotSupported(usdt);
        if (amount == 0) revert ZeroAmount();
        if (IRUSD(rusd).balanceOf(msg.sender) < amount) revert InsufficientBalance();

        uint256 usdtBalance = IERC20(usdt).balanceOf(address(this));
        if (usdtBalance < amount) revert InsufficientBalance();
        IRUSD(rusd).burn(amount, msg.sender);
       
        SafeERC20.safeTransfer(IERC20(usdt), msg.sender, amount);
        emit AssetWithdraw(msg.sender, usdt, amount);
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

    uint256[48] private __gap;
}
