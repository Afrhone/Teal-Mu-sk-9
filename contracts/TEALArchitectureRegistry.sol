// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/// @title TEALArchitectureRegistry
/// @notice On-chain address book for the TEAL protocol and connected modules.
contract TEALArchitectureRegistry is AccessControl {
    bytes32 public constant GOVERNANCE_ROLE = keccak256("GOVERNANCE_ROLE");

    bytes32 public constant TOKEN = keccak256("TOKEN");
    bytes32 public constant ESCROW = keccak256("ESCROW");
    bytes32 public constant EXCHANGE = keccak256("EXCHANGE");
    bytes32 public constant TREASURY = keccak256("TREASURY");
    bytes32 public constant DAO = keccak256("DAO");
    bytes32 public constant ART_ENGINE = keccak256("ART_ENGINE");
    bytes32 public constant RAG_GATEWAY = keccak256("RAG_GATEWAY");
    bytes32 public constant ROUTER = keccak256("ROUTER");

    mapping(bytes32 => address) public modules;
    mapping(bytes32 => string) public textConfig;

    event ModuleSet(bytes32 indexed key, address indexed module);
    event TextConfigSet(bytes32 indexed key, string value);

    error ZeroAddress();

    constructor(address admin, address treasury) {
        if (admin == address(0) || treasury == address(0)) revert ZeroAddress();

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(GOVERNANCE_ROLE, msg.sender);

        if (admin != msg.sender) {
            _grantRole(DEFAULT_ADMIN_ROLE, admin);
            _grantRole(GOVERNANCE_ROLE, admin);
        }

        modules[TREASURY] = treasury;
        emit ModuleSet(TREASURY, treasury);
    }

    function setModule(bytes32 key, address module) external onlyRole(GOVERNANCE_ROLE) {
        if (module == address(0)) revert ZeroAddress();
        modules[key] = module;
        emit ModuleSet(key, module);
    }

    function setTextConfig(bytes32 key, string calldata value) external onlyRole(GOVERNANCE_ROLE) {
        textConfig[key] = value;
        emit TextConfigSet(key, value);
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(AccessControl)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }
}
