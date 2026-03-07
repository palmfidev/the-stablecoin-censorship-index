# The Stablecoin Censorship Index

A public, immutable, censorship-proof registry of every USDC and USDT freeze event — published on-chain to Base.

Every freeze is recorded permanently. No one — not even the deployer — can delete or modify the records. Anyone can submit a freeze with a cryptographic Merkle proof that it actually happened on Ethereum.

## Why

Stablecoin issuers (Circle, Tether) can freeze any wallet holding their tokens. These freezes happen silently on-chain with no public accountability. The Stablecoin Censorship Index changes that.

## How It Works

1. **Index** — Monitors USDC and USDT contracts on Ethereum for freeze events (`Blacklisted`, `AddedBlackList`)
2. **Verify** — Each freeze submission includes a Merkle proof verified on-chain. No trust required.
3. **Record** — Freeze records are written to an append-only smart contract on Base. No delete. No modify. No upgrade proxy.
4. **Display** — A public dashboard reads directly from the contract.

## Architecture

```text
Ethereum                        Base
┌───────────────────┐          ┌──────────────────────────┐
│ USDC Contract     │          │  FreezeRegistry.sol      │
│ USDT Contract     │          │                          │
│                   │          │  submitFreeze(           │
│  Blacklisted()    │──proof──▶│    proof,                │
│  AddedBlackList() │          │    frozenAddr,           │
│                   │          │    amount, ...           │
└───────────────────┘          │  )                       │
                               │                          │
                               │  ✓ verifies Merkle proof │
                               │  ✓ append-only storage   │
                               │  ✓ no delete / no modify │
                               │  ✓ no upgrade proxy      │
                               └──────────┬───────────────┘
                                          │
                                ┌─────────┴───────────┐
                                │    Dashboard        │
                                │  (reads from chain) │
                                └─────────────────────┘
```

## Stack

- **Contracts:** Solidity, Foundry
- **Chain:** Base (OP Stack L2)
- **Indexer / Relayer:** TypeScript, Viem
- **Frontend:** Next.js

## Development

```bash
# Install Foundry: https://book.getfoundry.sh/getting-started/installation
forge build
forge test
```

## License

MIT
