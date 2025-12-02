// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title ITreasury
/// @dev Interface for the Treasury contract.
interface ITreasury {
    /// @notice Transfers ERC20 tokens from the Treasury contract to a target address.
    /// @param tokenAddress The address of the ERC20 token.
    /// @param recipientAddress The address to transfer the tokens to.
    /// @param amount The amount of tokens to transfer.
    function transferERC20(address tokenAddress, address recipientAddress, uint256 amount) external;

    /// @notice Returns the address of the USDT token.
    /// @return The address of the USDT token.
    function getUSDTAddress() external view returns (address);

    /// @notice Returns the address of the RUSD token.
    /// @return The address of the RUSD token.
    function getRUSDAddress() external view returns (address);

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
    ) external;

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
    ) external;

    /// @notice Claims a pending sRUSD redeem after cooldown period
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRedeem(address owner) external returns (uint256);

    /// @notice Claims a pending sRUSD redeem with owner permission (bypasses cooldown)
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRedeemWithOwner(address owner) external returns (uint256);

    /// @notice Claims a pending RUSD redeem after cooldown period
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRusdRedeem(address owner) external returns (uint256);

    /// @notice Claims a pending RUSD redeem with owner permission (bypasses cooldown)
    /// @param owner The owner of the redeem request
    /// @return The amount of assets claimed
    function claimRusdRedeemWithOwner(address owner) external returns (uint256);

    /// @notice Returns the pending sRUSD redeem information for an owner
    /// @param owner The owner address
    /// @return assets The amount of assets to be claimed
    /// @return shares The amount of shares redeemed
    /// @return receiver The address to receive the assets
    /// @return readyAt The timestamp when the redeem can be claimed
    /// @return asset The asset address
    function sRusdPendingRedeems(address owner) external view returns (
        uint256 assets,
        uint256 shares,
        address receiver,
        uint256 readyAt,
        address asset
    );

    /// @notice Returns the pending RUSD redeem information for an owner
    /// @param owner The owner address
    /// @return assets The amount of assets to be claimed
    /// @return shares The amount of RUSD burned
    /// @return receiver The address to receive the assets
    /// @return readyAt The timestamp when the redeem can be claimed
    /// @return asset The asset address
    function rusdPendingRedeems(address owner) external view returns (
        uint256 assets,
        uint256 shares,
        address receiver,
        uint256 readyAt,
        address asset
    );
}
