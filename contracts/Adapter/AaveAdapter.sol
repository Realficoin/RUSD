// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {ILendingAdapter} from "../interfaces/ILendingAdapter.sol";
import {IAave} from "../interfaces/IAave.sol";


contract AaveAdapter is OwnableUpgradeable, UUPSUpgradeable, ILendingAdapter {
    using SafeERC20 for IERC20;
    using Math for uint256;

    /// @notice ERC20 underlying asset
    IERC20 public asset;

    /// @notice Aave pool contract
    IAave public aavePool;

    IERC20 public aaveToken;

    /// @notice Vault contract address that can call withdraw and deposit
    address public vault;

    /// @notice adapter name
    string private _adapterName;

    error TransferFailed();
    error Unauthorized();

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers(); 
    }

    function initialize(
        address _asset,
        address _aavePool,
        address _aaveToken,
        string memory _name,
        address _owner
    ) external initializer {
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();

        aaveToken = IERC20(_aaveToken);
        asset = IERC20(_asset);
        aavePool = IAave(_aavePool);
        _adapterName = _name;
    }

    modifier onlyVault() {
        if (msg.sender != vault) revert Unauthorized();
        _;
    }

    function setVault(address _vault) external onlyOwner {
        require(_vault != address(0), "Invalid vault");
        vault = _vault;
    }

    function deposit(uint256 assets) external override onlyVault returns (uint256) {
        asset.safeTransferFrom(msg.sender, address(this), assets);
        IERC20(asset).approve(address(aavePool), assets);
        aavePool.supply(address(asset), assets, address(this), 0);
        return assets;
    }

    function withdraw(uint256 assets) external override onlyVault returns (uint256) {
        uint256 beforeBalance = asset.balanceOf(address(this));
        aavePool.withdraw(address(asset), assets, address(this));
        uint256 afterBalance = asset.balanceOf(address(this));

        uint256 received = afterBalance - beforeBalance;
        if (received < assets) revert TransferFailed();

        asset.safeTransfer(msg.sender, received);
        return received;
    }

    function underlying() external view override returns (address) {
        return address(asset);
    }

    function totalAssets() external view override returns (uint256) {
        return aaveToken.balanceOf(address(this));
    }

    function name() external view returns (string memory) {
        return _adapterName;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    uint256[50] private __gap;
}
