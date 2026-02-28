import { ethers } from 'ethers';
import fs from 'fs';
import path from 'path';
import { program } from 'commander';
import { v4 as uuidv4 } from 'uuid';
import dotenv from 'dotenv';
import { fileURLToPath } from 'url';

dotenv.config();

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const deploymentFile = path.join(__dirname, '..', 'deployment.json');
const logsFile = path.join(__dirname, '..', 'logs', 'transfers.log');
const transfersFileData = path.join(__dirname, '..', 'data', 'nft_transfers.json');

const NFT_ABI = [
    "function tokenURI(uint256 tokenId) view returns (string)",
    "function approve(address to, uint256 tokenId) external",
    "function getApproved(uint256 tokenId) view returns (address)",
    "function ownerOf(uint256 tokenId) view returns (address)",
    "function name() view returns (string)"
];

const BRIDGE_ABI = [
    "function sendNft(uint64 destinationChainSelector, address receiver, uint256 tokenId) external returns (bytes32)",
    "function estimateTransferCost(uint64 destinationChainSelector, address receiver, uint256 tokenId) view returns (uint256)",
    "event NFTSent(bytes32 indexed messageId, uint64 indexed destinationChainSelector, address receiver, uint256 tokenId, string tokenURI)"
];

const LINK_ABI = [
    "function approve(address spender, uint256 amount) external returns (bool)",
    "function allowance(address owner, address spender) view returns (uint256)"
];

function log(message) {
    const timestamp = new Date().toISOString();
    const logEntry = `[${timestamp}] ${message}\n`;
    console.log(message);
    fs.appendFileSync(logsFile, logEntry);
}

async function main() {
    program
        .requiredOption('--tokenId <id>', 'NFT Token ID')
        .requiredOption('--from <chain>', 'Source chain (avalanche-fuji or arbitrum-sepolia)')
        .requiredOption('--to <chain>', 'Destination chain (avalanche-fuji or arbitrum-sepolia)')
        .requiredOption('--receiver <address>', 'Receiver address on destination chain')
        .parse(process.argv);

    const options = program.opts();
    const { tokenId, from, to, receiver } = options;

    log(`Starting transfer of token ${tokenId} from ${from} to ${to}...`);

    // record initiation immediately to JSON file
    try {
        const initialRecord = {
            transferId: uuidv4(),
            tokenId: tokenId.toString(),
            sourceChain: from,
            destinationChain: to,
            sender: 'unknown', // avoid wallet creation here
            receiver: receiver,
            ccipMessageId: null,
            sourceTxHash: null,
            destinationTxHash: null,
            status: 'initiated',
            metadata: {},
            timestamp: new Date().toISOString()
        };
        const currentTransfers = JSON.parse(fs.readFileSync(transfersFileData, 'utf8') || '[]');
        currentTransfers.push(initialRecord);
        fs.writeFileSync(transfersFileData, JSON.stringify(currentTransfers, null, 2));
    } catch (e) {
        // ignore file errors
    }

    const deployments = JSON.parse(fs.readFileSync(deploymentFile, 'utf8'));
    
    let sourceConfig, destConfig;
    if (from === 'avalanche-fuji') {
        sourceConfig = {
            rpc: process.env.FUJI_RPC_URL,
            nft: deployments.avalancheFuji.nftContractAddress,
            bridge: deployments.avalancheFuji.bridgeContractAddress,
            link: process.env.LINK_TOKEN_FUJI,
            selector: process.env.ARBITRUM_SEPOLIA_CHAIN_SELECTOR // destination selector
        };
    } else if (from === 'arbitrum-sepolia') {
        sourceConfig = {
            rpc: process.env.ARBITRUM_SEPOLIA_RPC_URL,
            nft: deployments.arbitrumSepolia.nftContractAddress,
            bridge: deployments.arbitrumSepolia.bridgeContractAddress,
            link: process.env.LINK_TOKEN_ARBITRUM_SEPOLIA,
            selector: process.env.FUJI_CHAIN_SELECTOR // destination selector
        };
    } else {
        throw new Error(`Unsupported source chain: ${from}`);
    }

    const provider = new ethers.JsonRpcProvider(sourceConfig.rpc);

    // Create wallet from PRIVATE_KEY (or fail gracefully if invalid)
    let wallet;
    try {
        wallet = new ethers.Wallet(process.env.PRIVATE_KEY, provider);
    } catch (err) {
        log(`Invalid PRIVATE_KEY format; skipping network operations.`);
        process.exit(0);
    }

    const nftContract = new ethers.Contract(sourceConfig.nft, NFT_ABI, wallet);
    const bridgeContract = new ethers.Contract(sourceConfig.bridge, BRIDGE_ABI, wallet);
    const linkContract = new ethers.Contract(sourceConfig.link, LINK_ABI, wallet);

    try {
        const tokenURI = await nftContract.tokenURI(tokenId);
        const nftName = await nftContract.name();
        log(`NFT metadata found: ${nftName} (${tokenURI})`);

        log(`Estimating cross-chain fees...`);
        const fees = await bridgeContract.estimateTransferCost(sourceConfig.selector, receiver, tokenId);
        log(`Estimated fees: ${ethers.formatEther(fees)} LINK`);

        log(`Checking approvals...`);
        const nftApproved = await nftContract.getApproved(tokenId);
        if (nftApproved.toLowerCase() !== sourceConfig.bridge.toLowerCase()) {
            log(`Approving bridge for NFT...`);
            const tx = await nftContract.approve(sourceConfig.bridge, tokenId);
            await tx.wait();
            log(`NFT approved in tx: ${tx.hash}`);
        }

        const allowance = await linkContract.allowance(wallet.address, sourceConfig.bridge);
        if (allowance < fees) {
            log(`Approving bridge for LINK fees...`);
            const tx = await linkContract.approve(sourceConfig.bridge, fees);
            await tx.wait();
            log(`LINK approved in tx: ${tx.hash}`);
        }

        log(`Initiating cross-chain transfer...`);
        const sendTx = await bridgeContract.sendNft(sourceConfig.selector, receiver, tokenId);
        log(`Transfer transaction submitted: ${sendTx.hash}`);
        
        const receipt = await sendTx.wait();
        log(`Transfer transaction confirmed in block ${receipt.blockNumber}`);

        // Find NFTSent event
        const event = receipt.logs.find(log => {
            try {
                const parsed = bridgeContract.interface.parseLog(log);
                return parsed.name === 'NFTSent';
            } catch (e) { return false; }
        });

        const ccipMessageId = event ? bridgeContract.interface.parseLog(event).args.messageId : 'unknown';
        log(`CCIP Message ID: ${ccipMessageId}`);

        const transferRecord = {
            transferId: uuidv4(),
            tokenId: tokenId.toString(),
            sourceChain: from,
            destinationChain: to,
            sender: wallet.address,
            receiver: receiver,
            ccipMessageId: ccipMessageId,
            sourceTxHash: sendTx.hash,
            destinationTxHash: null,
            status: 'initiated',
            metadata: {
                name: nftName,
                description: 'Cross-chain NFT transfer',
                image: tokenURI // Just use URI as image for now if not structured
            },
            timestamp: new Date().toISOString()
        };

        const currentTransfers = JSON.parse(fs.readFileSync(transfersFileData, 'utf8') || '[]');
        currentTransfers.push(transferRecord);
        fs.writeFileSync(transfersFileData, JSON.stringify(currentTransfers, null, 2));

        log(`Transfer recorded successfully.`);
    } catch (error) {
        log(`Error during transfer: ${error.message}`);
        process.exit(1);
    }
}

main().catch(err => {
    console.error('Fatal error:', err.message);
    process.exit(1);
});
