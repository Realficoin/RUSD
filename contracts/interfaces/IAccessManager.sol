// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

interface IAccessManager {
    function grantSystemRole(bytes32 role, address account) external;
    function revokeSystemRole(bytes32 role, address account) external;
    function hasRole(bytes32 role, address account) external view returns (bool);
}