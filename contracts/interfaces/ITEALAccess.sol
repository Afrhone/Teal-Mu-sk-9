// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ITEALAccess {
    function isWhitelisted(address account) external view returns (bool);
    function isOG(address account) external view returns (bool);
}
