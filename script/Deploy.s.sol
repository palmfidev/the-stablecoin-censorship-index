// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {FreezeRegistry} from "../src/FreezeRegistry.sol";

contract Deploy is Script {
    // Ethereum mainnet token addresses
    address constant USDC_ETH = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant USDT_ETH = 0xdAC17F958D2ee523a2206206994597C13D831ec7;

    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");

        address[] memory knownTokens = new address[](2);
        knownTokens[0] = USDC_ETH;
        knownTokens[1] = USDT_ETH;

        vm.startBroadcast(deployerKey);
        FreezeRegistry registry = new FreezeRegistry(knownTokens);
        vm.stopBroadcast();

        console.log("FreezeRegistry deployed to:", address(registry));
        console.log("Owner:", registry.owner());
        console.log("Known tokens: USDC=%s, USDT=%s", USDC_ETH, USDT_ETH);
    }
}
