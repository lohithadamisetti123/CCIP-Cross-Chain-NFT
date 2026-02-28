// script/Configure.s.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "forge-std/Script.sol";
import {CrossChainNFT} from "../src/CrossChainNFT.sol";
import {CCIPNFTBridge} from "../src/CCIPNFTBridge.sol";

contract ConfigureScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address bridgeAddress = vm.envAddress("BRIDGE_ADDRESS");
        address nftAddress = vm.envAddress("NFT_ADDRESS");
        uint64 remoteChainSelector = uint64(vm.envUint("REMOTE_CHAIN_SELECTOR"));
        address remoteBridgeAddress = vm.envAddress("REMOTE_BRIDGE_ADDRESS");
        bool isSource = vm.envBool("IS_SOURCE");

        CCIPNFTBridge bridge = CCIPNFTBridge(bridgeAddress);
        CrossChainNFT nft = CrossChainNFT(nftAddress);

        vm.startBroadcast(deployerPrivateKey);

        // Allowlist the remote chain and bridge sender
        bridge.allowlistSourceChain(remoteChainSelector, true);
        bridge.allowlistSender(remoteBridgeAddress, true);

        // If this is the source chain (Fuji), mint a test NFT
        if (isSource) {
            // Note: In our current setup, only the bridge can mint.
            // But we need to mint one for the user to transfer.
            // Actually, CrossChainNFT.mint is onlyBridge.
            // We might need to temporarily set the bridge to the deployer OR
            // add a mint function to the bridge for testing.
            // Let's assume the user wants to mint it.

            // To mint for the user, we can temporarily set bridge to deployer
            address oldBridge = nft.bridge();
            nft.setBridge(vm.addr(deployerPrivateKey));
            nft.mint(vm.addr(deployerPrivateKey), 1, "https://example.com/nft/1");
            nft.setBridge(oldBridge);

            console.log("Minted NFT ID 1 to:", vm.addr(deployerPrivateKey));
        }

        vm.stopBroadcast();

        console.log("Configuration complete for bridge:", bridgeAddress);
    }
}
