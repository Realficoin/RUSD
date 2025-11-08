// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ILendingAdapter} from "./interfaces/ILendingAdapter.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {IAccessManager} from "./interfaces/IAccessManager.sol";
import {AccessRoles} from "./access/AccessRoles.sol";

contract Vault is Initializable, OwnableUpgradeable, UUPSUpgradeable {
    using Math for uint256;
    using SafeERC20 for IERC20;

    IERC20 private _asset;

    // 1 = Aave, 2 = Venus 等等
    mapping(uint8 => ILendingAdapter) public adapters;
    uint8[] public supportedAdapters;

    IAccessManager public accessManager;



    event AdapterAdded(uint8 adapterId, address adapter);
    event AdapterRemoved(uint8 adapterId);


    error AccessManagerNotSet();
    error Unauthorized();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address asset_, address owner_, address accessManager_) public initializer {
        require(asset_ != address(0), "Invalid asset");
        require(owner_ != address(0), "Invalid owner");
        __Ownable_init(owner_);
        __UUPSUpgradeable_init();

        _asset = IERC20(asset_);
        accessManager = IAccessManager(accessManager_);
    }

    function setAccessManager(address manager) external onlyOwner {
        require(manager != address(0), "manager zero");
        accessManager = IAccessManager(manager);
    }

    modifier onlyVaultRole() {
        if (address(accessManager) == address(0)) revert AccessManagerNotSet();
        if (!accessManager.hasRole(AccessRoles.VAULT_ROLE, msg.sender)) revert Unauthorized();
        _;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    function addLendingAdapter(uint8 adapterId, address adapter) public onlyOwner {
        require(adapter != address(0), "adapter zero");
        require(!isSupportOfLending(adapterId), "adapter already added");

        supportedAdapters.push(adapterId);
        adapters[adapterId] = ILendingAdapter(adapter);
        emit AdapterAdded(adapterId, adapter);
    }

    function getSupportedAdapters() public view returns (uint8[] memory) {
        return supportedAdapters;
    }

    function removeLendingAdapter(uint8 adapterId) public onlyOwner {
        require(isSupportOfLending(adapterId), "adapter not added");

        for (uint8 i = 0; i < supportedAdapters.length; i++) {
            if (supportedAdapters[i] == adapterId) {
                supportedAdapters[i] = supportedAdapters[supportedAdapters.length - 1];
                supportedAdapters.pop();
                break;
            }
        }
        delete adapters[adapterId];
        emit AdapterRemoved(adapterId);
    }

    function asset() public view returns (address) {
        return address(_asset);
    }

    function isSupportOfLending(uint8 adapterId) public view returns (bool) {
        return address(adapters[adapterId]) != address(0);
    }

    function totalAssets() public view returns (uint256) {
        uint256 total = 0;
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            total += adapters[supportedAdapters[i]].totalAssets();
        }
        return total;
    }

    function deposit(uint256 assets, uint8 adapterId) external onlyVaultRole returns (uint256) {
        IERC20 token = _asset;
        token.safeTransferFrom(msg.sender, address(this), assets);
        token.safeIncreaseAllowance(address(adapters[adapterId]), assets);
        adapters[adapterId].deposit(assets);
        return assets;
    }

    function withdraw(uint256 assets, uint8 adapterId) external onlyVaultRole  returns (uint256) {
        adapters[adapterId].withdraw(assets);
        _asset.safeTransfer(msg.sender, assets);
        return assets;
    }


    uint256[50] private __gap;
}
