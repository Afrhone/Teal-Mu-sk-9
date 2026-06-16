// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";

import {TEALToken} from "../contracts/TEALToken.sol";
import {TEALArchitectureRegistry} from "../contracts/TEALArchitectureRegistry.sol";
import {TEALEscrow} from "../contracts/TEALEscrow.sol";
import {TEALExchange} from "../contracts/TEALExchange.sol";

contract DeployTEAL is Script {
    function run()
        external
        returns (
            TEALToken token,
            TEALArchitectureRegistry registry,
            TEALEscrow escrow,
            TEALExchange exchange
        )
    {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address admin = vm.envAddress("ADMIN");
        address treasury = vm.envAddress("TREASURY");
        uint256 fixedSupply = vm.envOr("TEAL_FIXED_SUPPLY", uint256(1_000_000_000 ether));

        vm.startBroadcast(deployerPrivateKey);

        token = new TEALToken(admin, treasury, fixedSupply);
        registry = new TEALArchitectureRegistry(admin, treasury);
        escrow = new TEALEscrow(admin, address(token), treasury);
        exchange = new TEALExchange(admin, address(token), treasury);

        token.grantRole(token.TRANSFER_AGENT_ROLE(), address(escrow));
        token.grantRole(token.TRANSFER_AGENT_ROLE(), address(exchange));

        token.setGateExempt(address(escrow), true);
        token.setGateExempt(address(exchange), true);

        registry.setModule(registry.TOKEN(), address(token));
        registry.setModule(registry.ESCROW(), address(escrow));
        registry.setModule(registry.EXCHANGE(), address(exchange));
        registry.setModule(registry.TREASURY(), treasury);
        registry.setTextConfig(keccak256("SYMBOL"), "TEAL");
        registry.setTextConfig(keccak256("VERSION"), "0.1.0");

        vm.stopBroadcast();
    }
}
