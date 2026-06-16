# TEAL DeFi Protocol

A compact, modular Solidity protocol for `$TEAL`:

- `TEALToken`: fixed-supply ERC-20, no public mint, whitelist/OG tiers, transfer gate, pause controls, Permit.
- `TEALEscrow`: peer-to-peer escrow for ERC-20 or native ETH assets.
- `TEALExchange`: custody-based P2P exchange/order book for ERC-20 or native ETH pairs.
- `TEALArchitectureRegistry`: simple on-chain registry for connecting token, escrow, exchange, DAO, treasury, art engine, RAG gateway, router, or other modules.

## Important model

This is **not a token-sale contract**. The token supply is minted exactly once at deployment to the treasury. Escrow and exchange only move assets already deposited or approved by users.

The escrow and exchange also block a configured treasury address from selling `$TEAL` through these modules, so the included architecture does not encode a primary sale path.

## Install

```bash
curl -L https://foundry.paradigm.xyz | bash
foundryup

make deps
cp .env.example .env
# edit .env
source .env
make build
make test
```

## Deploy

```bash
source .env
make deploy-sepolia
```

## Wiring pattern

The deploy script:

1. Deploys fixed-supply `$TEAL`.
2. Deploys registry, escrow, exchange.
3. Grants `TRANSFER_AGENT_ROLE` to escrow and exchange.
4. Marks escrow/exchange as gate-exempt modules.
5. Registers module addresses.

For production, put `ADMIN` and `TREASURY` behind multisigs or governance, deploy to testnet first, and get an independent audit.
