// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Initializable} from "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import {AccessControlUpgradeable} from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import {AccessRoles} from "./AccessRoles.sol";

contract AccessManager is Initializable, AccessControlUpgradeable, UUPSUpgradeable {
    event AdminChanged(address indexed newAdmin);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    // 初始化时设置系统管理员（拥有 ADMIN_ROLE）
    function initialize(address admin) public initializer {
        require(admin != address(0), "Invalid admin");
        __AccessControl_init();
        __UUPSUpgradeable_init();

        _grantRole(AccessRoles.ADMIN_ROLE, admin);
        _grantRole(DEFAULT_ADMIN_ROLE, admin);

        _setRoleAdmin(AccessRoles.TREASURY_ROLE, AccessRoles.ADMIN_ROLE);
        _setRoleAdmin(AccessRoles.MARKET_ROLE,   AccessRoles.ADMIN_ROLE);
        _setRoleAdmin(AccessRoles.VAULT_ROLE,    AccessRoles.ADMIN_ROLE);
        _setRoleAdmin(AccessRoles.SRUSD_ROLE,    AccessRoles.ADMIN_ROLE);
        _setRoleAdmin(AccessRoles.CONFIG_ROLE,   AccessRoles.ADMIN_ROLE);
        _setRoleAdmin(AccessRoles.MINT_RUSD_ROLE,AccessRoles.ADMIN_ROLE);
        emit AdminChanged(admin);
    }

    // function grantRole(bytes32 role, address account) external override onlyRole(AccessRoles.ADMIN_ROLE) {
    //     _grantRole(role, account);
    // }

    // function revokeRole(bytes32 role, address account) external override onlyRole(AccessRoles.ADMIN_ROLE) {
    //     _revokeRole(role, account);
    // }


    // UUPS 升级授权
    function _authorizeUpgrade(address newImplementation) internal override onlyRole(AccessRoles.ADMIN_ROLE) {}
}