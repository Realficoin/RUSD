// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20Upgradeable} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuardUpgradeable} from "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {AccessRoles} from "./access/AccessRoles.sol";
import {IAccessManager} from "./interfaces/IAccessManager.sol";


contract RUSD is
    Initializable,
    ERC20Upgradeable,
    OwnableUpgradeable,
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable
{
    using SafeERC20 for IERC20;

    IAccessManager public accessManager;

    error ZeroAmount();
    error InsufficientBalance();
    error Unauthorized();
    error InvalidAddress();
    error AccessManagerNotSet();

    event AuthorizedAdded(address indexed account);
    event AuthorizedRemoved(address indexed account);
    event Minted(address indexed to, uint256 amount);
    event Burned(address indexed from, uint256 amount);

    constructor() {
        _disableInitializers();
    }

    function initialize(address _owner, address _accessManager) external initializer {
        if (_owner == address(0)) revert InvalidAddress();
        __ERC20_init("Real USD", "RUSD");
        __Ownable_init(_owner);
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();
        // _grantRole(AccessRoles.MINT_RUSD_ROLE, _accessManager);
        accessManager = IAccessManager(_accessManager);
    }

    function setAccessManager(address manager) external onlyOwner {
        require(manager != address(0), "manager zero");
        accessManager = IAccessManager(manager);
    }

    modifier onlyAuthorized() {
        if (address(accessManager) == address(0)) revert AccessManagerNotSet();
        if (!accessManager.hasRole(AccessRoles.MINT_RUSD_ROLE, msg.sender)) revert Unauthorized();
        _;
    }

  
    function mint(uint256 amount, address recipient) external nonReentrant onlyAuthorized {
        if (amount == 0) revert ZeroAmount();
        _mint(recipient, amount);
        emit Minted(recipient, amount);
    }

    function burn(uint256 amount,address recipient) external nonReentrant onlyAuthorized {
        if (amount == 0) revert ZeroAmount();
        if (balanceOf(recipient) < amount) revert InsufficientBalance();
        _burn(recipient, amount);
        emit Burned(recipient, amount);
    }

     function burn(uint256 amount) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        if (balanceOf(msg.sender) < amount) revert InsufficientBalance();
        _burn(msg.sender, amount);
        emit Burned(msg.sender, amount);
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    uint256[47] private __gap;
}
