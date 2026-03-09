# The Stablecoin Censorship Index

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Solidity](https://img.shields.io/badge/Solidity-%5E0.8.24-363636?logo=solidity)](src/FreezeRegistry.sol)
[![Built with Foundry](https://img.shields.io/badge/Built%20with-Foundry-FFDB1C?logo=data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIyNCIgaGVpZ2h0PSIyNCIgdmlld0JveD0iMCAwIDI0IDI0Ij48cGF0aCBmaWxsPSIjMzYzNjM2IiBkPSJNMTIgMkw0IDdWMTdMMTIgMjJMMjAgMTdWN0wxMiAyWiIvPjwvc3ZnPg==)](https://book.getfoundry.sh/)
[![Chain: Base](https://img.shields.io/badge/Chain-Base-0052FF?logo=data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHdpZHRoPSIyNCIgaGVpZ2h0PSIyNCIgdmlld0JveD0iMCAwIDI0IDI0Ij48Y2lyY2xlIGN4PSIxMiIgY3k9IjEyIiByPSIxMCIgZmlsbD0id2hpdGUiLz48L3N2Zz4=)](https://base.org)
[![CI](https://github.com/palmfidev/the-stablecoin-censorship-index/actions/workflows/ci.yml/badge.svg)](https://github.com/palmfidev/the-stablecoin-censorship-index/actions/workflows/ci.yml)

---

A public, immutable, censorship-proof registry of every USDC and USDT freeze event — published on-chain to Base.

Every freeze is recorded permanently. No one — not even the deployer — can delete or modify the records. Anyone can submit a freeze with a cryptographic Merkle proof that it actually happened on Ethereum.

## Why

Stablecoin issuers (Circle, Tether) can freeze any wallet holding their tokens. These freezes happen silently on-chain with no public accountability. The Stablecoin Censorship Index changes that.

## How It Works

1. **Index** — Monitors USDC and USDT contracts on Ethereum for freeze events (`Blacklisted`, `AddedBlackList`)
2. **Verify** — Each freeze submission includes a Merkle-Patricia trie proof verified entirely on-chain. No trust required.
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

Full architecture documentation — C4 model, data flow diagrams, and sequence diagrams — is available in [`docs/architecture.md`](docs/architecture.md).

## Contracts

| Contract | Description |
|----------|-------------|
| [`FreezeRegistry.sol`](src/FreezeRegistry.sol) | Append-only registry. Accepts proof-verified freeze submissions and owner-bootstrapped historical backfill (permanently lockable). |
| [`RLPDecoder.sol`](src/lib/RLPDecoder.sol) | Minimal RLP decoder for block headers, receipts, and trie nodes. |
| [`MerklePatriciaProof.sol`](src/lib/MerklePatriciaProof.sol) | Merkle-Patricia trie inclusion proof verifier for the receipts trie. |

## Stack

- **Contracts:** Solidity ^0.8.24, Foundry
- **Chain:** Base (OP Stack L2)
- **Proof verification:** Custom RLP decoder + MPT verifier (zero external dependencies)
- **Indexer / Relayer:** TypeScript, Viem
- **Frontend:** Next.js

## Development

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- Git

### Quickstart

```bash
git clone <repo-url>
cd stablecoin-censorship-index
forge install --no-git foundry-rs/forge-std
forge build
forge test
```

### Build

```bash
forge build
```

### Test

```bash
forge test
```

### Test with gas reporting

```bash
forge test --gas-report
```

### Deploy

```bash
forge script script/Deploy.s.sol --rpc-url <BASE_RPC_URL> --broadcast
```

### Environment Variables

The deploy script reads from the shell environment. Export these before deployment:

- `BASE_RPC_URL` - Base RPC endpoint URL
- `PRIVATE_KEY` - Deployer private key used by `forge script`

Example:

```bash
export BASE_RPC_URL="https://mainnet.base.org"
export PRIVATE_KEY="0x..."
```

### Continuous Integration

CI runs on every push to `main`, every pull request, and manual dispatch:

- `forge fmt --check`
- `forge build --sizes`
- `forge test -vvv`

The workflow is split into a small entry workflow and a reusable Foundry checks workflow under `.github/workflows` to keep maintenance low and execution logic centralized.

## Design Principles

- **Immutability** — No admin can delete, modify, or upgrade the registry. Records are permanent.
- **Permissionless** — Anyone can submit a freeze with a valid Merkle proof. No gatekeepers.
- **Trustless** — Proof verification happens entirely on-chain. No oracles, no off-chain attestations.
- **Minimal dependencies** — RLP decoding and MPT verification are implemented from scratch. No external libraries.

## Security

If you discover a vulnerability, please report it responsibly by opening a [GitHub issue](https://github.com/palmfidev/the-stablecoin-censorship-index/issues) or contacting the maintainers directly.

## License

[MIT](LICENSE)
