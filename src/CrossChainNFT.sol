// src/CrossChainNFT.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract CrossChainNFT is ERC721URIStorage, Ownable {
    address public bridge;

    constructor(string memory name, string memory symbol, address initialOwner)
        ERC721(name, symbol)
        Ownable(initialOwner)
    {}

    // Modifier to allow only the bridge to call a function
    modifier onlyBridge() {
        _onlyBridge();
        _;
    }

    function _onlyBridge() internal view {
        require(msg.sender == bridge, "Caller is not the bridge");
    }

    // Function to set the bridge address
    function setBridge(address _bridge) external onlyOwner {
        bridge = _bridge;
    }

    // Mint a new NFT with a specific token URI. Only callable by the bridge.
    function mint(address to, uint256 tokenId, string memory tokenURI) external onlyBridge {
        _safeMint(to, tokenId);
        _setTokenURI(tokenId, tokenURI);
    }

    // Burn an existing NFT. Only callable by the token owner.
    function burn(uint256 tokenId) external {
        address owner = ownerOf(tokenId);
        require(
            msg.sender == owner || getApproved(tokenId) == msg.sender || isApprovedForAll(owner, msg.sender),
            "ERC721: caller is not token owner or approved"
        );
        _burn(tokenId);
    }
}
