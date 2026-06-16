// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {ITEALAccess} from "./interfaces/ITEALAccess.sol";

/// @title TEALEscrow
/// @notice P2P escrow for ERC-20 and native ETH assets.
/// @dev Blocks configured treasury from offering TEAL for consideration.
contract TEALEscrow is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    address public constant NATIVE = address(0);

    address public immutable teal;
    address public immutable treasury;

    uint256 public nextEscrowId = 1;

    enum Status {
        NONE,
        OPEN,
        FILLED,
        CANCELED,
        REFUNDED
    }

    struct EscrowOrder {
        address maker;
        address taker;
        address offerToken;
        uint256 offerAmount;
        address askToken;
        uint256 askAmount;
        uint64 deadline;
        bool whitelistOnly;
        bool ogOnly;
        Status status;
        string memo;
    }

    mapping(uint256 => EscrowOrder) public escrows;

    event EscrowCreated(
        uint256 indexed escrowId,
        address indexed maker,
        address indexed taker,
        address offerToken,
        uint256 offerAmount,
        address askToken,
        uint256 askAmount,
        uint64 deadline,
        bool whitelistOnly,
        bool ogOnly,
        string memo
    );
    event EscrowAccepted(uint256 indexed escrowId, address indexed taker);
    event EscrowCanceled(uint256 indexed escrowId);
    event EscrowRefunded(uint256 indexed escrowId);

    error ZeroAddress();
    error ZeroAmount();
    error BadNativeAmount();
    error NotOpen();
    error NotMaker();
    error NotTaker();
    error Expired();
    error NotExpired();
    error NotWhitelisted();
    error NotOG();
    error PrimaryTokenSaleBlocked();
    error NativeTransferFailed();

    constructor(address admin, address teal_, address treasury_) {
        if (admin == address(0) || teal_ == address(0) || treasury_ == address(0)) {
            revert ZeroAddress();
        }

        teal = teal_;
        treasury = treasury_;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);

        if (admin != msg.sender) {
            _grantRole(DEFAULT_ADMIN_ROLE, admin);
            _grantRole(PAUSER_ROLE, admin);
        }
    }

    receive() external payable {}

    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    function createEscrow(
        address taker,
        address offerToken,
        uint256 offerAmount,
        address askToken,
        uint256 askAmount,
        uint64 deadline,
        bool whitelistOnly,
        bool ogOnly,
        string calldata memo
    ) external payable nonReentrant whenNotPaused returns (uint256 escrowId) {
        if (offerAmount == 0 || askAmount == 0) revert ZeroAmount();
        if (deadline <= block.timestamp) revert Expired();

        _checkAccess(msg.sender, whitelistOnly, ogOnly);
        _blockPrimarySale(msg.sender, offerToken);

        escrowId = nextEscrowId++;

        escrows[escrowId] = EscrowOrder({
            maker: msg.sender,
            taker: taker,
            offerToken: offerToken,
            offerAmount: offerAmount,
            askToken: askToken,
            askAmount: askAmount,
            deadline: deadline,
            whitelistOnly: whitelistOnly,
            ogOnly: ogOnly,
            status: Status.OPEN,
            memo: memo
        });

        _pullAsset(offerToken, msg.sender, offerAmount);

        emit EscrowCreated(
            escrowId,
            msg.sender,
            taker,
            offerToken,
            offerAmount,
            askToken,
            askAmount,
            deadline,
            whitelistOnly,
            ogOnly,
            memo
        );
    }

    function acceptEscrow(uint256 escrowId) external payable nonReentrant whenNotPaused {
        EscrowOrder storage e = escrows[escrowId];

        if (e.status != Status.OPEN) revert NotOpen();
        if (block.timestamp > e.deadline) revert Expired();
        if (e.taker != address(0) && e.taker != msg.sender) revert NotTaker();

        _checkAccess(msg.sender, e.whitelistOnly, e.ogOnly);

        e.status = Status.FILLED;

        _pullAssetTo(e.askToken, msg.sender, e.maker, e.askAmount);
        _sendAsset(e.offerToken, msg.sender, e.offerAmount);

        emit EscrowAccepted(escrowId, msg.sender);
    }

    function cancelEscrow(uint256 escrowId) external nonReentrant {
        EscrowOrder storage e = escrows[escrowId];

        if (e.status != Status.OPEN) revert NotOpen();
        if (msg.sender != e.maker && !hasRole(DEFAULT_ADMIN_ROLE, msg.sender)) revert NotMaker();

        e.status = Status.CANCELED;
        _sendAsset(e.offerToken, e.maker, e.offerAmount);

        emit EscrowCanceled(escrowId);
    }

    function refundExpired(uint256 escrowId) external nonReentrant {
        EscrowOrder storage e = escrows[escrowId];

        if (e.status != Status.OPEN) revert NotOpen();
        if (block.timestamp <= e.deadline) revert NotExpired();

        e.status = Status.REFUNDED;
        _sendAsset(e.offerToken, e.maker, e.offerAmount);

        emit EscrowRefunded(escrowId);
    }

    function _checkAccess(address account, bool whitelistOnly, bool ogOnly) internal view {
        if (ogOnly) {
            if (!ITEALAccess(teal).isOG(account)) revert NotOG();
        } else if (whitelistOnly) {
            if (!ITEALAccess(teal).isWhitelisted(account)) revert NotWhitelisted();
        }
    }

    function _blockPrimarySale(address maker, address offerToken) internal view {
        if (maker == treasury && offerToken == teal) revert PrimaryTokenSaleBlocked();
    }

    function _pullAsset(address token, address from, uint256 amount) internal {
        if (token == NATIVE) {
            if (msg.value != amount) revert BadNativeAmount();
        } else {
            if (msg.value != 0) revert BadNativeAmount();
            IERC20(token).safeTransferFrom(from, address(this), amount);
        }
    }

    function _pullAssetTo(address token, address from, address to, uint256 amount) internal {
        if (token == NATIVE) {
            if (msg.value != amount) revert BadNativeAmount();
            _sendNative(to, amount);
        } else {
            if (msg.value != 0) revert BadNativeAmount();
            IERC20(token).safeTransferFrom(from, to, amount);
        }
    }

    function _sendAsset(address token, address to, uint256 amount) internal {
        if (token == NATIVE) {
            _sendNative(to, amount);
        } else {
            IERC20(token).safeTransfer(to, amount);
        }
    }

    function _sendNative(address to, uint256 amount) internal {
        (bool ok,) = payable(to).call{value: amount}("");
        if (!ok) revert NativeTransferFailed();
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
