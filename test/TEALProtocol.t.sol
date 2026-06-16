// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";

import {TEALToken} from "../contracts/TEALToken.sol";
import {TEALEscrow} from "../contracts/TEALEscrow.sol";
import {TEALExchange} from "../contracts/TEALExchange.sol";

contract TEALProtocolTest is Test {
    TEALToken token;
    TEALEscrow escrow;
    TEALExchange exchange;

    address admin = address(0xA11CE);
    address treasury = address(0x7E);
    address og = address(0x01);
    address wl = address(0x02);
    address outsider = address(0x03);

    uint256 supply = 1_000_000 ether;

    function setUp() public {
        token = new TEALToken(admin, treasury, supply);
        escrow = new TEALEscrow(admin, address(token), treasury);
        exchange = new TEALExchange(admin, address(token), treasury);

        token.grantRole(token.TRANSFER_AGENT_ROLE(), address(escrow));
        token.grantRole(token.TRANSFER_AGENT_ROLE(), address(exchange));
        token.setGateExempt(address(escrow), true);
        token.setGateExempt(address(exchange), true);

        token.setTier(og, TEALToken.Tier.OG);
        token.setTier(wl, TEALToken.Tier.WHITELIST);

        vm.prank(treasury);
        token.transfer(og, 100 ether);
    }

    function testFixedSupply() public {
        assertEq(token.totalSupply(), supply);
        assertEq(token.FIXED_SUPPLY(), supply);
    }

    function testWhitelistGateBlocksOutsider() public {
        vm.prank(og);
        vm.expectRevert();
        token.transfer(outsider, 1 ether);
    }

    function testWhitelistTransferWorks() public {
        vm.prank(og);
        token.transfer(wl, 1 ether);
        assertEq(token.balanceOf(wl), 1 ether);
    }

    function testTreasuryCannotCreatePrimarySaleInExchange() public {
        vm.startPrank(treasury);
        token.approve(address(exchange), 1 ether);
        vm.expectRevert(TEALExchange.PrimaryTokenSaleBlocked.selector);
        exchange.makeOrder(
            address(token),
            1 ether,
            address(0),
            1 ether,
            uint64(block.timestamp + 1 days),
            false,
            false,
            false,
            "blocked primary sale"
        );
        vm.stopPrank();
    }

    function testTreasuryCannotCreatePrimarySaleInEscrow() public {
        vm.startPrank(treasury);
        token.approve(address(escrow), 1 ether);
        vm.expectRevert(TEALEscrow.PrimaryTokenSaleBlocked.selector);
        escrow.createEscrow(
            address(0),
            address(token),
            1 ether,
            address(0),
            1 ether,
            uint64(block.timestamp + 1 days),
            false,
            false,
            "blocked primary sale"
        );
        vm.stopPrank();
    }
}
