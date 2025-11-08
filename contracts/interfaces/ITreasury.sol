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
    function exchangeToRUSD(uint256 amount) external;
    /// @notice Exchanges RUSD for the underlying asset.
    /// @param amount The amount of RUSD to exchange.
    function exchangeToAsset(uint256 amount) external;

    /// @notice Returns the address of the USDT token.
    /// @return The address of the USDT token.
    function getUSDTAddress() external view returns (address);

    /// @notice Returns the address of the RUSD token.
    /// @return The address of the RUSD token.
    function getRUSDAddress() external view returns (address);
}
