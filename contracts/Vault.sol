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

    // Allocation ratio for each adapter (in basis points, 10000 = 100%)
    // For example: adapterRatios[1] = 6000 means 60% allocated to Aave
    mapping(uint8 => uint256) public adapterRatios;

    // Total allocation ratio (should sum to 10000 = 100%)
    uint256 public totalRatio;

    event AdapterAdded(uint8 adapterId, address adapter);
    event AdapterRemoved(uint8 adapterId);
    event AllocationRatiosUpdated(uint8[] adapterIds, uint256[] ratios);
    event Rebalanced(uint8[] adapterIds, uint256[] amounts);


    error AccessManagerNotSet();
    error Unauthorized();
    error InvalidRatio();
    error RatiosNotSumTo100();
    error NoAdaptersConfigured();
    error AdapterNotFound(uint8 adapterId);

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

    /**
     * @notice Set allocation ratios for adapters and automatically rebalance
     * @param adapterIds Array of adapter IDs
     * @param ratios Array of ratios in basis points (10000 = 100%)
     * @dev Ratios must sum to 10000 (100%)
     * @dev Only owner can call this function
     * @dev Automatically triggers rebalance after updating ratios
     */
    function setAllocationRatios(uint8[] calldata adapterIds, uint256[] calldata ratios) external onlyOwner {
        require(adapterIds.length == ratios.length, "Arrays length mismatch");
        require(adapterIds.length > 0, "Empty arrays");
        
        uint256 sum = 0;
        uint256 basisPoints = 10000;
        
        // Validate all adapters exist and ratios are valid
        for (uint256 i = 0; i < adapterIds.length; i++) {
            if (!isSupportOfLending(adapterIds[i])) {
                revert AdapterNotFound(adapterIds[i]);
            }
            if (ratios[i] > basisPoints) {
                revert InvalidRatio();
            }
            sum += ratios[i];
        }
        
        // Ratios must sum to 100%
        if (sum != basisPoints) {
            revert RatiosNotSumTo100();
        }
        
        // Update ratios
        for (uint256 i = 0; i < adapterIds.length; i++) {
            adapterRatios[adapterIds[i]] = ratios[i];
        }
        
        totalRatio = sum;
        
        emit AllocationRatiosUpdated(adapterIds, ratios);
        
        // Automatically rebalance assets according to new ratios
        _rebalance();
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

    /**
     * @notice Deposit assets and distribute according to allocation ratios
     * @param assets Amount of assets to deposit
     * @return Total amount deposited
     * @dev Automatically distributes assets across all configured adapters based on their ratios
     * @dev Requires allocation ratios to be set via setAllocationRatios
     */
    function deposit(uint256 assets) external onlyVaultRole returns (uint256) {
        if (supportedAdapters.length == 0) {
            revert NoAdaptersConfigured();
        }
        
        // Check if ratios are set (totalRatio should be 10000)
        if (totalRatio != 10000) {
            revert RatiosNotSumTo100();
        }
        
        IERC20 token = _asset;
        token.safeTransferFrom(msg.sender, address(this), assets);
        
        uint256 basisPoints = 10000;
        uint256 totalDeposited = 0;
        uint256 remaining = assets;
        uint256 lastAdapterIndex = 0;
        bool hasLastAdapter = false;
        
        // Find the last adapter with non-zero ratio
        for (uint256 i = supportedAdapters.length; i > 0; i--) {
            uint8 adapterId = supportedAdapters[i - 1];
            if (adapterRatios[adapterId] > 0) {
                lastAdapterIndex = i - 1;
                hasLastAdapter = true;
                break;
            }
        }
        
        // Distribute assets according to ratios
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            uint8 adapterId = supportedAdapters[i];
            uint256 ratio = adapterRatios[adapterId];
            
            if (ratio == 0) {
                continue;
            }
            
            // Calculate allocation amount for this adapter
            uint256 allocation;
            if (hasLastAdapter && i == lastAdapterIndex) {
                // Last adapter with non-zero ratio gets the remaining amount to avoid rounding errors
                allocation = remaining;
            } else {
                allocation = (assets * ratio) / basisPoints;
                remaining -= allocation;
            }
            
            if (allocation > 0) {
                token.safeIncreaseAllowance(address(adapters[adapterId]), allocation);
                adapters[adapterId].deposit(allocation);
                totalDeposited += allocation;
            }
        }
        
        return totalDeposited;
    }

    /**
     * @notice Withdraw assets proportionally from all adapters
     * @param assets Amount of assets to withdraw
     * @return Total amount withdrawn
     * @dev Withdraws assets from all adapters according to their current allocation ratios
     */
    function withdraw(uint256 assets) public onlyVaultRole returns (uint256) {
        if (supportedAdapters.length == 0) {
            revert NoAdaptersConfigured();
        }
        
        uint256 totalAssets_ = totalAssets();
        if (totalAssets_ == 0) {
            return 0;
        }
        
        uint256 totalWithdrawn = 0;
        uint256 remaining = assets;
        
        // Withdraw proportionally from each adapter
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            uint8 adapterId = supportedAdapters[i];
            uint256 adapterAssets = adapters[adapterId].totalAssets();
            
            if (adapterAssets == 0) {
                continue;
            }
            
            // Calculate proportional withdrawal amount
            uint256 withdrawalAmount;
            if (i == supportedAdapters.length - 1) {
                // Last adapter covers the remaining amount
                withdrawalAmount = remaining;
            } else {
                withdrawalAmount = (assets * adapterAssets) / totalAssets_;
                remaining -= withdrawalAmount;
            }
            
            if (withdrawalAmount > 0 && withdrawalAmount <= adapterAssets) {
                uint256 withdrawn = adapters[adapterId].withdraw(withdrawalAmount);
                totalWithdrawn += withdrawn;
            }
        }
        
        if (totalWithdrawn > 0) {
            _asset.safeTransfer(msg.sender, totalWithdrawn);
        }
        
        return totalWithdrawn;
    }


    /**
     * @notice Rebalance assets across adapters according to current allocation ratios
     * @dev This function can be called manually to rebalance existing assets
     * @dev It calculates the target allocation for each adapter and moves assets accordingly
     */
    function rebalance() external onlyOwner {
        _rebalance();
    }

    /**
     * @notice Internal function to rebalance assets across adapters
     * @dev This function is called automatically when allocation ratios are updated
     * @dev It calculates the target allocation for each adapter and moves assets accordingly
     */
    function _rebalance() internal {
        if (supportedAdapters.length == 0) {
            revert NoAdaptersConfigured();
        }
        
        uint256 totalAssets_ = totalAssets();
        if (totalAssets_ == 0) {
            return;
        }
        
        uint256 basisPoints = 10000;
        uint256[] memory currentAmounts = new uint256[](supportedAdapters.length);
        uint256[] memory targetAmounts = new uint256[](supportedAdapters.length);
        uint8[] memory adapterIds = new uint8[](supportedAdapters.length);
        
        // Calculate current and target amounts for each adapter
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            uint8 adapterId = supportedAdapters[i];
            adapterIds[i] = adapterId;
            
            uint256 currentAmount = adapters[adapterId].totalAssets();
            currentAmounts[i] = currentAmount;
            
            uint256 ratio = adapterRatios[adapterId];
            uint256 targetAmount = (totalAssets_ * ratio) / basisPoints;
            targetAmounts[i] = targetAmount;
        }
        
        // Withdraw from adapters that have excess
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            if (currentAmounts[i] > targetAmounts[i]) {
                uint8 adapterId = adapterIds[i];
                uint256 excess = currentAmounts[i] - targetAmounts[i];
                
                // Withdraw excess from this adapter
                if (excess > 0) {
                    adapters[adapterId].withdraw(excess);
                }
            }
        }
        
        // Get the total amount available for rebalancing (withdrawn excess + any balance in vault)
        uint256 availableBalance = _asset.balanceOf(address(this));
        
        // Distribute available balance to adapters that need more
        uint256 remaining = availableBalance;
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            if (targetAmounts[i] > currentAmounts[i] && remaining > 0) {
                uint8 adapterId = adapterIds[i];
                uint256 needed = targetAmounts[i] - currentAmounts[i];
                uint256 toDeposit = needed < remaining ? needed : remaining;
                
                if (toDeposit > 0) {
                    _asset.safeIncreaseAllowance(address(adapters[adapterId]), toDeposit);
                    adapters[adapterId].deposit(toDeposit);
                    remaining -= toDeposit;
                }
            }
        }
        
        // Get final amounts after rebalancing
        uint256[] memory finalAmounts = new uint256[](supportedAdapters.length);
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            finalAmounts[i] = adapters[adapterIds[i]].totalAssets();
        }
        
        emit Rebalanced(adapterIds, finalAmounts);
    }

    /**
     * @notice Get allocation ratio for an adapter
     * @param adapterId Adapter ID
     * @return Allocation ratio in basis points
     */
    function getAllocationRatio(uint8 adapterId) external view returns (uint256) {
        return adapterRatios[adapterId];
    }

    /**
     * @notice Get allocation ratios for all adapters
     * @return adapterIds Array of adapter IDs
     * @return ratios Array of allocation ratios in basis points
     */
    function getAllocationRatios() external view returns (uint8[] memory adapterIds, uint256[] memory ratios) {
        adapterIds = supportedAdapters;
        ratios = new uint256[](supportedAdapters.length);
        for (uint256 i = 0; i < supportedAdapters.length; i++) {
            ratios[i] = adapterRatios[supportedAdapters[i]];
        }
    }

    uint256[48] private __gap;
}
