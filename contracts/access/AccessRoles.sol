// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

library AccessRoles {
    // 系统管理员（可以升级权限中心、授予/撤销角色）
    bytes32 public constant ADMIN_ROLE = keccak256("ADMIN_ROLE");

    // 业务角色示例（按需扩展/调整命名）
    bytes32 public constant TREASURY_ROLE = keccak256("TREASURY_ROLE");
    bytes32 public constant MARKET_ROLE   = keccak256("MARKET_ROLE");
    bytes32 public constant VAULT_ROLE    = keccak256("VAULT_ROLE");
    bytes32 public constant SRUSD_ROLE    = keccak256("SRUSD_ROLE");
    bytes32 public constant CONFIG_ROLE   = keccak256("CONFIG_ROLE");
    bytes32 public constant MINT_RUSD_ROLE     = keccak256("MINT_RUSD_ROLE");
}