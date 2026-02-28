// script/Deploy.s.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {Script, console} from "forge-std/Script.sol";
import {CrossChainNFT} from "../src/CrossChainNFT.sol";
import {CCIPNFTBridge} from "../src/CCIPNFTBridge.sol";

contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address router = vm.envAddress("CCIP_ROUTER");
        address link = vm.envAddress("LINK_TOKEN");

        vm.startBroadcast(deployerPrivateKey);

        // Deploy NFT
        CrossChainNFT nft = new CrossChainNFT("CrossChainNFT", "CCNFT", vm.addr(deployerPrivateKey));

        // Deploy Bridge
        CCIPNFTBridge bridge = new CCIPNFTBridge(router, link, address(nft));

        // Set bridge in NFT
        nft.setBridge(address(bridge));

        vm.stopBroadcast();

        console.log("NFT Contract deployed at:", address(nft));
        console.log("Bridge Contract deployed at:", address(bridge));
    }
}
