// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable/access/OwnableUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {IVenus} from "../interfaces/IVenus.sol";
import {ILendingAdapter} from "../interfaces/ILendingAdapter.sol";


contract VenusAdapter is OwnableUpgradeable, UUPSUpgradeable, ILendingAdapter {
    using SafeERC20 for IERC20;
    using Math for uint256;

    /// @notice ERC20 underlying asset
    IERC20 public asset;

    /// @notice Venus pool contract
    IVenus public venusPool;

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
        address _venusPool,
        string memory _name,
        address _owner
    ) external initializer {
        __Ownable_init(_owner);
        __UUPSUpgradeable_init();

        asset = IERC20(_asset);
        venusPool = IVenus(_venusPool);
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

    function deposit(uint256 assets) public override onlyVault returns (uint256) {
        asset.safeTransferFrom(msg.sender, address(this), assets);
        IERC20(address(asset)).approve(address(venusPool), assets);
        uint256 mintAmount = venusPool.mint(assets);
        if (mintAmount >= assets) revert TransferFailed();
        return mintAmount;
    }


    function withdraw(uint256 assets) public override onlyVault returns (uint256) {
        uint256 redeemAmount = totalAssets();
        if (redeemAmount < assets) revert TransferFailed();

        uint256 beforeBalance = asset.balanceOf(address(this));
        venusPool.redeemUnderlying(assets);
        uint256 afterBalance = asset.balanceOf(address(this));

        uint256 withdrawn = afterBalance - beforeBalance;
        if (withdrawn < assets) revert TransferFailed();
        asset.safeTransfer(msg.sender, withdrawn);
        return withdrawn;
    }

    function totalAssets() public view override returns (uint256) {
        uint256 vBalance = venusPool.balanceOf(address(this));
        if (vBalance == 0) return 0;

        uint256 exchangeRate = venusPool.exchangeRateStored(); // 1e18 precision
        return (vBalance * exchangeRate) / 1e18;
    }


    function underlying() external view override returns (address) {
        return address(asset);
    }

    function name() external view returns (string memory) {
        return _adapterName;
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    uint256[50] private __gap;
}
