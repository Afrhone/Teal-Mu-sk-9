// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Burnable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";

/// @title TEALToken
/// @notice Fixed-supply ERC-20 with whitelist/OG transfer gating.
/// @dev No mint function exists after constructor mint.
contract TEALToken is ERC20, ERC20Burnable, ERC20Permit, AccessControl, Pausable {
    bytes32 public constant GOVERNANCE_ROLE = keccak256("GOVERNANCE_ROLE");
    bytes32 public constant WHITELIST_MANAGER_ROLE = keccak256("WHITELIST_MANAGER_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    bytes32 public constant TRANSFER_AGENT_ROLE = keccak256("TRANSFER_AGENT_ROLE");

    enum Tier {
        NONE,
        WHITELIST,
        OG
    }

    uint256 public immutable FIXED_SUPPLY;
    bool public transferGateEnabled = true;

    mapping(address => Tier) private _tiers;
    mapping(address => bool) public gateExempt;

    event TierSet(address indexed account, Tier tier);
    event GateExemptSet(address indexed account, bool exempt);
    event TransferGateSet(bool enabled);

    error ZeroAddress();
    error ZeroAmount();
    error ArrayLengthMismatch();
    error TransferGateClosed(address from, address to);

    constructor(address admin, address treasury, uint256 fixedSupply)
        ERC20("Teal", "TEAL")
        ERC20Permit("Teal")
    {
        if (admin == address(0) || treasury == address(0)) revert ZeroAddress();
        if (fixedSupply == 0) revert ZeroAmount();

        FIXED_SUPPLY = fixedSupply;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(GOVERNANCE_ROLE, msg.sender);
        _grantRole(WHITELIST_MANAGER_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);
        _grantRole(TRANSFER_AGENT_ROLE, msg.sender);

        if (admin != msg.sender) {
            _grantRole(DEFAULT_ADMIN_ROLE, admin);
            _grantRole(GOVERNANCE_ROLE, admin);
            _grantRole(WHITELIST_MANAGER_ROLE, admin);
            _grantRole(PAUSER_ROLE, admin);
            _grantRole(TRANSFER_AGENT_ROLE, admin);
        }

        _tiers[treasury] = Tier.OG;
        emit TierSet(treasury, Tier.OG);

        _mint(treasury, fixedSupply);
    }

    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    function setTransferGateEnabled(bool enabled) external onlyRole(GOVERNANCE_ROLE) {
        transferGateEnabled = enabled;
        emit TransferGateSet(enabled);
    }

    function setGateExempt(address account, bool exempt) external onlyRole(GOVERNANCE_ROLE) {
        if (account == address(0)) revert ZeroAddress();
        gateExempt[account] = exempt;
        emit GateExemptSet(account, exempt);
    }

    function setTier(address account, Tier newTier) external onlyRole(WHITELIST_MANAGER_ROLE) {
        if (account == address(0)) revert ZeroAddress();
        _tiers[account] = newTier;
        emit TierSet(account, newTier);
    }

    function batchSetTier(address[] calldata accounts, Tier[] calldata tiers_)
        external
        onlyRole(WHITELIST_MANAGER_ROLE)
    {
        if (accounts.length != tiers_.length) revert ArrayLengthMismatch();

        for (uint256 i = 0; i < accounts.length; i++) {
            if (accounts[i] == address(0)) revert ZeroAddress();
            _tiers[accounts[i]] = tiers_[i];
            emit TierSet(accounts[i], tiers_[i]);
        }
    }

    function tierOf(address account) external view returns (Tier) {
        return _tiers[account];
    }

    function isWhitelisted(address account) public view returns (bool) {
        return _tiers[account] == Tier.WHITELIST || _tiers[account] == Tier.OG;
    }

    function isOG(address account) public view returns (bool) {
        return _tiers[account] == Tier.OG;
    }

    function _isAllowed(address account) internal view returns (bool) {
        return isWhitelisted(account);
    }

    function _update(address from, address to, uint256 value) internal override whenNotPaused {
        if (transferGateEnabled && from != address(0) && to != address(0)) {
            bool bypass = gateExempt[from]
                || gateExempt[to]
                || hasRole(TRANSFER_AGENT_ROLE, _msgSender());

            if (!bypass && (!_isAllowed(from) || !_isAllowed(to))) {
                revert TransferGateClosed(from, to);
            }
        }

        super._update(from, to, value);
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
