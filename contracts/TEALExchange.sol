// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {ITEALAccess} from "./interfaces/ITEALAccess.sol";

/// @title TEALExchange
/// @notice Custody-based P2P exchange for ERC-20 and native ETH assets.
/// @dev This is not an AMM and not a token-sale contract.
contract TEALExchange is AccessControl, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");
    address public constant NATIVE = address(0);

    address public immutable teal;
    address public immutable treasury;

    uint256 public nextOrderId = 1;

    enum Status {
        NONE,
        OPEN,
        FILLED,
        CANCELED
    }

    struct Order {
        address maker;
        address sellToken;
        uint256 sellAmount;
        uint256 sellRemaining;
        address buyToken;
        uint256 buyAmount;
        uint256 buyRemaining;
        uint64 deadline;
        bool whitelistOnly;
        bool ogOnly;
        bool allowPartial;
        Status status;
        string memo;
    }

    mapping(uint256 => Order) public orders;

    event OrderCreated(
        uint256 indexed orderId,
        address indexed maker,
        address sellToken,
        uint256 sellAmount,
        address buyToken,
        uint256 buyAmount,
        uint64 deadline,
        bool whitelistOnly,
        bool ogOnly,
        bool allowPartial,
        string memo
    );
    event OrderFilled(uint256 indexed orderId, address indexed taker, uint256 sellAmountOut, uint256 costIn);
    event OrderCanceled(uint256 indexed orderId, uint256 returnedAmount);

    error ZeroAddress();
    error ZeroAmount();
    error BadNativeAmount();
    error NotOpen();
    error NotMaker();
    error Expired();
    error NotWhitelisted();
    error NotOG();
    error PartialFillNotAllowed();
    error InvalidPartialFill();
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

    function makeOrder(
        address sellToken,
        uint256 sellAmount,
        address buyToken,
        uint256 buyAmount,
        uint64 deadline,
        bool whitelistOnly,
        bool ogOnly,
        bool allowPartial,
        string calldata memo
    ) external payable nonReentrant whenNotPaused returns (uint256 orderId) {
        if (sellAmount == 0 || buyAmount == 0) revert ZeroAmount();
        if (deadline <= block.timestamp) revert Expired();

        _checkAccess(msg.sender, whitelistOnly, ogOnly);
        _blockPrimarySale(msg.sender, sellToken);

        orderId = nextOrderId++;

        orders[orderId] = Order({
            maker: msg.sender,
            sellToken: sellToken,
            sellAmount: sellAmount,
            sellRemaining: sellAmount,
            buyToken: buyToken,
            buyAmount: buyAmount,
            buyRemaining: buyAmount,
            deadline: deadline,
            whitelistOnly: whitelistOnly,
            ogOnly: ogOnly,
            allowPartial: allowPartial,
            status: Status.OPEN,
            memo: memo
        });

        _pullAsset(sellToken, msg.sender, sellAmount);

        emit OrderCreated(
            orderId,
            msg.sender,
            sellToken,
            sellAmount,
            buyToken,
            buyAmount,
            deadline,
            whitelistOnly,
            ogOnly,
            allowPartial,
            memo
        );
    }

    function fillOrder(uint256 orderId, uint256 sellAmountOut)
        external
        payable
        nonReentrant
        whenNotPaused
        returns (uint256 costIn)
    {
        Order storage o = orders[orderId];

        if (o.status != Status.OPEN) revert NotOpen();
        if (block.timestamp > o.deadline) revert Expired();
        if (sellAmountOut == 0 || sellAmountOut > o.sellRemaining) revert ZeroAmount();

        _checkAccess(msg.sender, o.whitelistOnly, o.ogOnly);

        if (!o.allowPartial && sellAmountOut != o.sellRemaining) {
            revert PartialFillNotAllowed();
        }

        if (sellAmountOut == o.sellRemaining) {
            costIn = o.buyRemaining;
        } else {
            costIn = _ceilMulDiv(sellAmountOut, o.buyAmount, o.sellAmount);
            if (costIn == 0 || costIn >= o.buyRemaining) revert InvalidPartialFill();
        }

        o.sellRemaining -= sellAmountOut;
        o.buyRemaining -= costIn;

        if (o.sellRemaining == 0) {
            o.status = Status.FILLED;
        }

        _pullAssetTo(o.buyToken, msg.sender, o.maker, costIn);
        _sendAsset(o.sellToken, msg.sender, sellAmountOut);

        emit OrderFilled(orderId, msg.sender, sellAmountOut, costIn);
    }

    function cancelOrder(uint256 orderId) external nonReentrant {
        Order storage o = orders[orderId];

        if (o.status != Status.OPEN) revert NotOpen();
        if (msg.sender != o.maker && !hasRole(DEFAULT_ADMIN_ROLE, msg.sender)) revert NotMaker();

        uint256 returned = o.sellRemaining;
        o.sellRemaining = 0;
        o.status = Status.CANCELED;

        _sendAsset(o.sellToken, o.maker, returned);

        emit OrderCanceled(orderId, returned);
    }

    function cancelExpiredOrder(uint256 orderId) external nonReentrant {
        Order storage o = orders[orderId];

        if (o.status != Status.OPEN) revert NotOpen();
        if (block.timestamp <= o.deadline) revert Expired();

        uint256 returned = o.sellRemaining;
        o.sellRemaining = 0;
        o.status = Status.CANCELED;

        _sendAsset(o.sellToken, o.maker, returned);

        emit OrderCanceled(orderId, returned);
    }

    function _checkAccess(address account, bool whitelistOnly, bool ogOnly) internal view {
        if (ogOnly) {
            if (!ITEALAccess(teal).isOG(account)) revert NotOG();
        } else if (whitelistOnly) {
            if (!ITEALAccess(teal).isWhitelisted(account)) revert NotWhitelisted();
        }
    }

    function _blockPrimarySale(address maker, address sellToken) internal view {
        if (maker == treasury && sellToken == teal) revert PrimaryTokenSaleBlocked();
    }

    function _ceilMulDiv(uint256 x, uint256 y, uint256 denominator) internal pure returns (uint256) {
        uint256 product = x * y;
        return product == 0 ? 0 : ((product - 1) / denominator) + 1;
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
