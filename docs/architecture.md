# Architecture — The Stablecoin Censorship Index

## C4 Model

### Level 1: System Context

```mermaid
C4Context
    title System Context — The Stablecoin Censorship Index

    Person(journalist, "Journalist / Researcher", "Queries freeze data for reporting")
    Person(submitter, "Proof Submitter", "Anyone with a valid freeze proof")
    Person(operator, "Relayer Operator", "Runs the convenience relayer service")

    System(sci, "Stablecoin Censorship Index", "Immutable on-chain registry of stablecoin freeze events")

    System_Ext(ethereum, "Ethereum L1", "Source of USDC/USDT freeze events")
    System_Ext(base, "Base L2", "Hosts the FreezeRegistry contract")
    System_Ext(twitter, "Twitter/X", "Amplification channel for new freezes")

    Rel(submitter, sci, "Submits freeze proofs")
    Rel(journalist, sci, "Reads freeze data")
    Rel(sci, ethereum, "Reads freeze events & block data")
    Rel(sci, base, "Writes/reads freeze records")
    Rel(sci, twitter, "Posts new freeze notifications")
```

### Level 2: Container Diagram

```mermaid
C4Container
    title Container Diagram — The Stablecoin Censorship Index

    Person(user, "Public User", "Views freeze data")
    Person(submitter, "Proof Submitter", "Submits verified freezes")

    System_Boundary(sci, "Stablecoin Censorship Index") {
        Container(registry, "FreezeRegistry", "Solidity, Base L2", "Append-only on-chain registry. Verifies Merkle proofs. Stores freeze records permanently.")
        Container(indexer, "Event Indexer", "TypeScript, Viem", "Monitors Ethereum for new freeze events. Queries historical events.")
        Container(proofgen, "Proof Generator", "TypeScript, Viem", "Fetches receipts, builds MPT proofs, encodes calldata for the contract.")
        Container(relayer, "Relayer", "TypeScript, Viem", "Convenience service that auto-submits new freezes. Not required — anyone can submit.")
        Container(dashboard, "Dashboard", "Next.js", "Public web UI. Reads freeze records directly from the contract.")
        Container(bot, "Twitter Bot", "TypeScript", "Listens to FreezeRecorded events. Posts to Twitter/X.")
    }

    System_Ext(ethereum, "Ethereum L1", "USDC & USDT contracts")
    System_Ext(base, "Base L2", "OP Stack rollup")

    Rel(user, dashboard, "Views freeze data", "HTTPS")
    Rel(submitter, registry, "submitFreeze(proof)", "Base RPC")
    Rel(indexer, ethereum, "eth_getLogs, eth_getTransactionReceipt", "Ethereum RPC")
    Rel(proofgen, ethereum, "eth_getProof, eth_getBlockByNumber", "Ethereum RPC")
    Rel(relayer, registry, "submitFreeze(proof)", "Base RPC")
    Rel(relayer, indexer, "New freeze events")
    Rel(relayer, proofgen, "Proof generation requests")
    Rel(dashboard, registry, "getFreezes(), totalFreezes()", "Base RPC")
    Rel(bot, registry, "FreezeRecorded events", "Base WebSocket")
    Rel(registry, base, "Deployed on")
```

### Level 3: Component Diagram — FreezeRegistry Contract

```mermaid
C4Component
    title Component Diagram — FreezeRegistry Contract

    Container_Boundary(registry, "FreezeRegistry.sol") {
        Component(submit, "submitFreeze()", "Public entry point. Decodes proof, delegates verification, records freeze.")
        Component(backfill, "batchSubmitHistorical()", "Owner-only. Batch-writes historical data. Lockable.")
        Component(blockcache, "storeCurrentL1BlockHash()", "Public. Caches L1 block hashes for future proof verification.")
        Component(verify, "_verifyProof()", "Internal. Validates block header hash, receiptsRoot, MPT proof, and log contents.")
        Component(receipt, "_validateFreezeLog()", "Internal. Decodes receipt, extracts log, checks event signature and frozen address.")
        Component(record, "_record()", "Internal. Dedup check, storage write, event emission.")
        Component(views, "View Functions", "totalFreezes(), getFreezes(), freezes(), recorded()")
    }

    Container_Boundary(libs, "Libraries") {
        Component(rlp, "RLPDecoder", "Decodes RLP-encoded block headers, receipts, and trie nodes.")
        Component(mpt, "MerklePatriciaProof", "Verifies Merkle-Patricia trie inclusion proofs.")
    }

    Container_Ext(l1block, "L1Block Precompile", "0x420...015. Provides current L1 block number and hash.")

    Rel(submit, verify, "Delegates proof verification")
    Rel(submit, record, "Records verified freeze")
    Rel(backfill, record, "Records historical freeze")
    Rel(verify, receipt, "Validates log contents")
    Rel(verify, mpt, "Verifies MPT proof")
    Rel(verify, rlp, "Decodes block header")
    Rel(receipt, rlp, "Decodes receipt and logs")
    Rel(blockcache, l1block, "Reads current L1 block hash")
    Rel(verify, blockcache, "Reads cached block hash")
```

---

## Data Flow Diagrams

### DFD Level 0: System Overview

```mermaid
flowchart LR
    ETH[(Ethereum L1<br/>USDC & USDT<br/>Freeze Events)]
    IDX[Event Indexer]
    PG[Proof Generator]
    REL[Relayer]
    REG[(FreezeRegistry<br/>on Base L2)]
    DASH[Dashboard]
    BOT[Twitter Bot]
    USER((Public User))
    SUB((Independent<br/>Submitter))

    ETH -->|freeze events| IDX
    ETH -->|receipts & proofs| PG
    IDX -->|event data| PG
    PG -->|encoded proofs| REL
    REL -->|submitFreeze tx| REG
    SUB -->|submitFreeze tx| REG
    REG -->|freeze records| DASH
    REG -->|FreezeRecorded events| BOT
    DASH -->|freeze data| USER
    BOT -->|tweet| USER
```

### DFD Level 1: Proof Submission Flow

```mermaid
flowchart TD
    subgraph Ethereum L1
        USDC[USDC Contract]
        USDT[USDT Contract]
        BLOCK[Block Header<br/>receiptsRoot]
        RECEIPT[Transaction Receipt<br/>containing freeze log]
    end

    subgraph Off-Chain Services
        IDX[Event Indexer<br/>detects new freeze]
        PG[Proof Generator<br/>builds MPT proof]
        REL[Relayer<br/>submits to Base]
    end

    subgraph Base L2
        BHC[Block Hash Cache<br/>l1BlockHashes mapping]
        VER[Proof Verifier<br/>_verifyProof]
        LOG[Log Validator<br/>_validateFreezeLog]
        REC[Record Storage<br/>_record]
        L1B[L1Block Precompile]
    end

    USDC -->|Blacklisted event| IDX
    USDT -->|AddedBlackList event| IDX
    IDX -->|tx hash, block number| PG
    PG -->|fetch receipt| RECEIPT
    PG -->|fetch block header| BLOCK
    PG -->|encoded proof| REL
    REL -->|submitFreeze| VER

    L1B -->|current L1 hash| BHC
    BHC -->|stored block hash| VER
    VER -->|verify header hash| BHC
    VER -->|verify receipt in trie| LOG
    LOG -->|validated freeze| REC
```

### DFD Level 2: Historical Backfill Flow

```mermaid
flowchart TD
    subgraph One-Time Bootstrap
        IDX[Indexer queries all<br/>historical freeze events]
        BAL[Fetch balance at<br/>freeze block for each]
        BATCH[Format as<br/>BackfillEntry array]
    end

    subgraph FreezeRegistry
        BF[batchSubmitHistorical<br/>owner-only]
        REC[_record for each entry]
        LOCK[lockBackfill<br/>permanent, irreversible]
    end

    IDX --> BAL --> BATCH --> BF --> REC
    BF -->|after all batches| LOCK
    LOCK -.->|permanently disables| BF

    style LOCK fill:#f96,stroke:#333
```

---

## Sequence Diagrams

### Proof-Verified Freeze Submission

```mermaid
sequenceDiagram
    participant E as Ethereum L1
    participant I as Event Indexer
    participant P as Proof Generator
    participant R as Relayer
    participant F as FreezeRegistry (Base)
    participant L as L1Block Precompile

    Note over E: USDC.blacklist(address) is called
    E->>I: Blacklisted(address) event emitted

    I->>P: New freeze detected (txHash, blockNumber)
    P->>E: eth_getTransactionReceipt(txHash)
    E-->>P: RLP-encoded receipt
    P->>E: eth_getBlockByNumber(blockNumber)
    E-->>P: RLP-encoded block header
    P->>E: eth_getProof (receipts trie)
    E-->>P: MPT proof nodes

    P->>P: Encode FreezeProof struct

    Note over R: Ensure block hash is cached
    R->>F: storeCurrentL1BlockHash()
    F->>L: number(), hash()
    L-->>F: (blockNumber, blockHash)
    F->>F: l1BlockHashes[blockNumber] = blockHash

    R->>F: submitFreeze(chain, token, addr, amount, block, ts, txHash, proofData)

    Note over F: Proof Verification
    F->>F: keccak256(rlpBlockHeader) == l1BlockHashes[blockNumber]?
    F->>F: Extract receiptsRoot from block header (field index 5)
    F->>F: MerklePatriciaProof.verify(receipt, txIndex, proofNodes, receiptsRoot)
    F->>F: Decode receipt → logs[logIndex]
    F->>F: Check topics[0] == Blacklisted or AddedBlackList sig
    F->>F: Check topics[1] == expectedFrozenAddress
    F->>F: Check log.address == expectedToken

    Note over F: Record Storage
    F->>F: Check duplicate (keccak256 of key fields)
    F->>F: freezes.push(FreezeRecord)
    F->>F: Emit FreezeRecorded event
```

### Historical Backfill

```mermaid
sequenceDiagram
    participant O as Owner (Deployer)
    participant E as Ethereum L1
    participant I as Indexer
    participant F as FreezeRegistry (Base)

    Note over I: One-time historical data collection
    I->>E: Query all Blacklisted events (block 0 → now)
    E-->>I: ~1000+ freeze events
    I->>E: For each: get balance at freeze block
    E-->>I: Token balances

    Note over O: Batch submission (owner only)
    loop For each batch of ~50 entries
        O->>F: batchSubmitHistorical(entries[])
        F->>F: Verify msg.sender == owner
        F->>F: Verify !backfillLocked
        F->>F: For each: check knownToken, check duplicate, store, emit
    end

    Note over O: Permanently lock backfill
    O->>F: lockBackfill()
    F->>F: backfillLocked = true (irreversible)
    F->>F: Emit BackfillLocked

    Note over F: Owner backfill path permanently disabled.<br/>All future submissions require Merkle proof.
```

### Dashboard Read Flow

```mermaid
sequenceDiagram
    participant U as User (Browser)
    participant D as Dashboard (Next.js)
    participant F as FreezeRegistry (Base RPC)

    U->>D: Load page
    D->>F: totalFreezes()
    F-->>D: count (e.g., 1247)
    D->>F: getFreezes(offset=0, limit=50)
    F-->>D: FreezeRecord[50]
    D->>D: Render table, stats, chart
    D-->>U: Freeze data displayed

    Note over U: User searches for an address
    U->>D: Search: 0xabc...
    D->>D: Filter cached records or query by address
    D-->>U: Matching freeze records
```

### Block Hash Caching

```mermaid
sequenceDiagram
    participant A as Anyone
    participant F as FreezeRegistry (Base)
    participant L as L1Block Precompile

    Note over A: Must be called within ~256 L1 blocks<br/>of the target block to capture its hash

    A->>F: storeCurrentL1BlockHash()
    F->>L: number()
    L-->>F: currentL1BlockNumber
    F->>L: hash()
    L-->>F: currentL1BlockHash
    F->>F: l1BlockHashes[currentL1BlockNumber] = currentL1BlockHash
    F->>F: Emit L1BlockHashStored(blockNumber, blockHash)

    Note over F: Hash is now permanently available<br/>for proof verification against this block
```

> **Operational Note — Timing Dependency**
>
> The L1Block precompile only exposes the *current* L1 block's hash. Once an L1
> block ages past the ~256-block window, its hash is no longer available from the
> precompile and can never be cached. This creates a critical timing dependency:
>
> 1. The relayer **must** call `storeCurrentL1BlockHash()` while the freeze's
>    source block is still within the 256-block window (~51 minutes at 12 s/block).
> 2. Only **after** the hash is cached can the relayer submit a proof referencing
>    that block.
>
> To stay ahead, the relayer should run a **heartbeat** that proactively caches
> L1 block hashes (e.g., every ~50 L1 blocks / ~10 minutes). This ensures hashes
> are available well before any freeze proof needs them, and tolerates brief
> relayer downtime without losing the caching window.
