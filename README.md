# Chainlink CCIP Cross-Chain NFT Bridge

This project implements a secure, production-ready cross-chain NFT bridge using Chainlink CCIP (Cross-Chain Interoperability Protocol). It uses a "burn-and-mint" mechanism to ensure the total supply of NFTs remains constant across multiple chains.

## Project Structure

- `src/`: Solidity smart contracts (`CrossChainNFT.sol`, `CCIPNFTBridge.sol`).
- `script/`: Foundry deployment scripts.
- `cli/`: Node.js CLI tool for initiating cross-chain transfers.
- `data/`: Directory for storing transfer records (`nft_transfers.json`).
- `logs/`: Directory for storing operation logs (`transfers.log`).
- `foundry.toml`: Foundry configuration with dependency remappings.
- `package.json`: Node.js project configuration and scripts.
- `Dockerfile` & `docker-compose.yml`: Containerization setup for the CLI tool.

## Requirements

- Foundry (for smart contract development and deployment)
- Node.js & npm (for the CLI tool)
- Docker & Docker Compose (for containerized execution)
- Private Key with testnet funds (AVAX on Fuji, ETH on Arbitrum Sepolia, and LINK on both)

## Setup

1. Clone the repository.
2. Install Node.js dependencies:
   ```bash
   npm install
   ```
3. Create a `.env` file based on `.env.example` and fill in your `PRIVATE_KEY` and RPC URLs.

## Deployment

To deploy the contracts to Avalanche Fuji or Arbitrum Sepolia, use the provided Foundry script:

```bash
# Example for Avalanche Fuji
source .env
forge script script/Deploy.s.sol --rpc-url $FUJI_RPC_URL --broadcast --verify
```

After deployment, update `deployment.json` with the deployed contract addresses.

## Test NFT

A test NFT has been pre-minted on **Avalanche Fuji** for testing purposes:

- **Token ID**: `1`
- **Source Chain**: Avalanche Fuji
- **Owner**: The address associated with the `PRIVATE_KEY` in `.env`.

## Using the CLI Tool

You can initiate a cross-chain transfer using the npm script:

```bash
npm run transfer -- --tokenId=1 --from=avalanche-fuji --to=arbitrum-sepolia --receiver=<RECEIVER_ADDRESS>
```

Alternatively, use Docker Compose:

```bash
docker-compose up -d
docker exec ccip-nft-bridge-cli npm run transfer -- --tokenId=1 --from=avalanche-fuji --to=arbitrum-sepolia --receiver=<RECEIVER_ADDRESS>
```

## Monitoring

- **Transaction Logs**: Check `./logs/transfers.log` for detailed operation logs.
- **Transfer Records**: Check `./data/nft_transfers.json` for a structured history of transfers.
- **CCIP Explorer**: Use the CCIP Message ID (emitted in logs) to track the status on the [Chainlink CCIP Explorer](https://ccip.chain.link/).

## Screenshots

The `docs/` folder contains example screenshots demonstrating the CLI, logs and transfer records. Preview them below or open the files in the `docs/` directory.

![CLI help](docs/image.png)

![Transfer log](docs/image1.png)

![Transfer record JSON](docs/image2.png)

![Docker container running](docs/image3.png)

![Deployment output / console](docs/image4.png)
