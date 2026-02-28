// src/CCIPNFTBridge.sol
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

import {IRouterClient} from "@chainlink/contracts-ccip/contracts/interfaces/IRouterClient.sol";
import {Client} from "@chainlink/contracts-ccip/contracts/libraries/Client.sol";
import {CCIPReceiver} from "@chainlink/contracts-ccip/contracts/applications/CCIPReceiver.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721Metadata} from "@openzeppelin/contracts/token/ERC721/extensions/IERC721Metadata.sol";
import {CrossChainNFT} from "./CrossChainNFT.sol";

contract CCIPNFTBridge is CCIPReceiver, IERC721Receiver, Ownable {
    CrossChainNFT public immutable NFT;
    IRouterClient public router;
    IERC20 public linkToken;

    // Mapping to track allowlisted source chains and senders
    mapping(uint64 => bool) public allowlistedChains;
    mapping(address => bool) public allowlistedSenders;

    event NFTSent(
        bytes32 messageId, uint64 destinationChainSelector, address receiver, uint256 tokenId, string tokenURI
    );

    event NFTReceived(bytes32 messageId, uint64 sourceChainSelector, address sender, address receiver, uint256 tokenId);

    constructor(address _router, address _link, address _nft) CCIPReceiver(_router) Ownable(msg.sender) {
        router = IRouterClient(_router);
        linkToken = IERC20(_link);
        NFT = CrossChainNFT(_nft);
    }

    function allowlistSourceChain(uint64 _sourceChainSelector, bool _allowed) external onlyOwner {
        allowlistedChains[_sourceChainSelector] = _allowed;
    }

    function allowlistSender(address _sender, bool _allowed) external onlyOwner {
        allowlistedSenders[_sender] = _allowed;
    }

    function sendNft(uint64 destinationChainSelector, address receiver, uint256 tokenId)
        external
        returns (bytes32 messageId)
    {
        string memory tokenURI = IERC721Metadata(address(NFT)).tokenURI(tokenId);

        // Burn the NFT on the source chain
        NFT.burn(tokenId);

        // Create the CCIP message
        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(receiver),
            data: abi.encode(tokenId, receiver, tokenURI),
            tokenAmounts: new Client.EVMTokenAmount[](0),
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 400_000})),
            feeToken: address(linkToken)
        });

        // Get the fee required to send the message
        uint256 fees = router.getFee(destinationChainSelector, message);

        // Transfer LINK from user to this contract to pay for CCIP fees
        bool success = linkToken.transferFrom(msg.sender, address(this), fees);
        require(success, "LINK transfer failed");

        // Approve the router to spend LINK
        linkToken.approve(address(router), fees);

        // Send the message
        messageId = router.ccipSend(destinationChainSelector, message);

        emit NFTSent(messageId, destinationChainSelector, receiver, tokenId, tokenURI);
    }

    function _ccipReceive(Client.Any2EVMMessage memory message) internal override {
        // Security checks: Validate source chain and sender
        require(allowlistedChains[message.sourceChainSelector], "Source chain not allowlisted");
        address sender = abi.decode(message.sender, (address));
        require(allowlistedSenders[sender], "Sender not allowlisted");

        (uint256 tokenId, address receiver, string memory tokenURI) =
            abi.decode(message.data, (uint256, address, string));

        // Mint the NFT on the destination chain
        NFT.mint(receiver, tokenId, tokenURI);

        emit NFTReceived(message.messageId, message.sourceChainSelector, sender, receiver, tokenId);
    }

    function estimateTransferCost(uint64 destinationChainSelector, address receiver, uint256 tokenId)
        external
        view
        returns (uint256)
    {
        string memory tokenURI = IERC721Metadata(address(NFT)).tokenURI(tokenId);

        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(receiver),
            data: abi.encode(tokenId, receiver, tokenURI),
            tokenAmounts: new Client.EVMTokenAmount[](0),
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 400_000})),
            feeToken: address(linkToken)
        });

        return router.getFee(destinationChainSelector, message);
    }

    function onERC721Received(address, address, uint256, bytes calldata) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }
}
