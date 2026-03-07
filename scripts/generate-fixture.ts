#!/usr/bin/env tsx
/**
 * MPT Proof Fixture Generator
 *
 * Generates Merkle-Patricia trie receipt proofs for use in Foundry tests.
 * Takes a transaction hash, reconstructs the block's receipts trie, and
 * outputs the proof data needed by FreezeRegistry.submitFreeze().
 *
 * Usage:
 *   npx tsx scripts/generate-fixture.ts --tx <TX_HASH> [--rpc <RPC_URL>]
 */

import { createPublicClient, http, type Hash, type TransactionReceipt } from "viem";
import { mainnet } from "viem/chains";
import { RLP } from "@ethereumjs/rlp";
import { Trie } from "@ethereumjs/trie";
import { hexToBytes, bytesToHex } from "@ethereumjs/util";
import { parseArgs } from "node:util";

// ─────────────────────────────────────────────
//  CLI Argument Parsing
// ─────────────────────────────────────────────

const { values } = parseArgs({
  options: {
    tx: { type: "string" },
    rpc: { type: "string", default: "https://ethereum-rpc.publicnode.com" },
    "log-index": { type: "string" },
  },
});

if (!values.tx) {
  console.error("Usage: npx tsx scripts/generate-fixture.ts --tx <TX_HASH> [--rpc <RPC_URL>] [--log-index <N>]");
  process.exit(1);
}

const txHash = values.tx as Hash;
const rpcUrl = values.rpc!;
const targetLogIndex = values["log-index"] !== undefined ? parseInt(values["log-index"]) : undefined;

// ─────────────────────────────────────────────
//  RPC Client
// ─────────────────────────────────────────────

const client = createPublicClient({
  chain: mainnet,
  transport: http(rpcUrl),
});

// ─────────────────────────────────────────────
//  RLP Encoding for Receipts
// ─────────────────────────────────────────────

/**
 * RLP-encodes a transaction receipt for inclusion in the receipts trie.
 *
 * Post-EIP-2718 (Berlin+): typed receipts are prefixed with the type byte
 * BEFORE the RLP payload (the type byte is NOT itself RLP-encoded).
 * Legacy (type 0) receipts are plain RLP.
 */
function rlpEncodeReceipt(receipt: TransactionReceipt): Uint8Array {
  const statusByte = receipt.status === "success" ? 1 : 0;

  const logs = receipt.logs.map((log) => [
    hexToBytes(log.address as `0x${string}`),
    log.topics.map((t) => hexToBytes(t)),
    hexToBytes(log.data),
  ]);

  const encoded = RLP.encode([
    statusByte === 0 ? Uint8Array.from([]) : Uint8Array.from([1]),
    bigIntToMinBytes(receipt.cumulativeGasUsed),
    hexToBytes(receipt.logsBloom),
    logs,
  ]);

  // Type prefix for EIP-2718 typed transactions
  const txType = receipt.type === "eip1559" ? 2
    : receipt.type === "eip2930" ? 1
    : receipt.type === "eip4844" ? 3
    : receipt.type === "eip7702" ? 4
    : 0; // legacy

  if (txType === 0) {
    return encoded;
  }

  // Prepend raw type byte (NOT RLP-encoded)
  const typed = new Uint8Array(1 + encoded.length);
  typed[0] = txType;
  typed.set(encoded, 1);
  return typed;
}

/** Convert a BigInt to the minimum number of bytes (no leading zeros). */
function bigIntToMinBytes(value: bigint): Uint8Array {
  if (value === 0n) return Uint8Array.from([]);
  let hex = value.toString(16);
  if (hex.length % 2 !== 0) hex = "0" + hex;
  const bytes = new Uint8Array(hex.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return bytes;
}

// ─────────────────────────────────────────────
//  Block Header RLP Encoding
// ─────────────────────────────────────────────

/**
 * Fetches a raw block and returns its RLP-encoded header.
 * We fetch the raw block via eth_getBlockByNumber and reconstruct the
 * header fields in the exact order specified by the yellow paper.
 */
async function fetchRlpBlockHeader(blockNumber: bigint): Promise<Uint8Array> {
  const block = await client.getBlock({ blockNumber });

  // Ethereum block header fields in canonical order (post-merge, pre-Cancun)
  // Additional fields may be present for post-Shanghai (withdrawalsRoot),
  // post-Cancun (blobGasUsed, excessBlobGas, parentBeaconBlockRoot)
  const headerFields: (Uint8Array | Uint8Array[])[] = [
    hexToBytes(block.parentHash),                          // parentHash
    hexToBytes(block.sha3Uncles),                          // ommersHash
    hexToBytes(block.miner as `0x${string}`),              // beneficiary
    hexToBytes(block.stateRoot),                           // stateRoot
    hexToBytes(block.transactionsRoot),                    // transactionsRoot
    hexToBytes(block.receiptsRoot),                        // receiptsRoot
    hexToBytes(block.logsBloom!),                          // logsBloom
    bigIntToMinBytes(block.difficulty),                    // difficulty
    bigIntToMinBytes(block.number!),                       // number
    bigIntToMinBytes(block.gasLimit),                      // gasLimit
    bigIntToMinBytes(block.gasUsed),                       // gasUsed
    bigIntToMinBytes(block.timestamp),                     // timestamp
    hexToBytes(block.extraData),                           // extraData
    hexToBytes(block.mixHash),                             // mixHash (prevRandao post-merge)
    hexToBytes(block.nonce!),                              // nonce
  ];

  // EIP-1559 (London): baseFeePerGas
  if (block.baseFeePerGas !== undefined && block.baseFeePerGas !== null) {
    headerFields.push(bigIntToMinBytes(block.baseFeePerGas));
  }

  // EIP-4895 (Shanghai): withdrawalsRoot
  if ((block as any).withdrawalsRoot) {
    headerFields.push(hexToBytes((block as any).withdrawalsRoot));
  }

  // EIP-4844 (Cancun): blobGasUsed, excessBlobGas, parentBeaconBlockRoot
  if ((block as any).blobGasUsed !== undefined && (block as any).blobGasUsed !== null) {
    headerFields.push(bigIntToMinBytes(BigInt((block as any).blobGasUsed)));
  }
  if ((block as any).excessBlobGas !== undefined && (block as any).excessBlobGas !== null) {
    headerFields.push(bigIntToMinBytes(BigInt((block as any).excessBlobGas)));
  }
  if ((block as any).parentBeaconBlockRoot) {
    headerFields.push(hexToBytes((block as any).parentBeaconBlockRoot));
  }

  // EIP-7685 (Prague): requestsHash
  if ((block as any).requestsHash) {
    headerFields.push(hexToBytes((block as any).requestsHash));
  }

  return RLP.encode(headerFields);
}

// ─────────────────────────────────────────────
//  Receipts Trie Construction & Proof Extraction
// ─────────────────────────────────────────────

async function buildReceiptsTrieAndProve(
  blockNumber: bigint,
  txIndex: number
): Promise<{
  proofNodes: Uint8Array[];
  rlpReceipt: Uint8Array;
  receiptsRoot: `0x${string}`;
}> {
  // Fetch the block to get all tx hashes
  const block = await client.getBlock({ blockNumber });
  const txCount = block.transactions.length;
  console.error(`Block ${blockNumber}: ${txCount} transactions`);

  // Fetch all receipts in the block
  console.error("Fetching all receipts (this may take a moment)...");
  const receipts: TransactionReceipt[] = [];

  // Batch in groups to avoid overwhelming the RPC
  const batchSize = 50;
  for (let i = 0; i < txCount; i += batchSize) {
    const batch = block.transactions.slice(i, i + batchSize);
    const batchReceipts = await Promise.all(
      batch.map((txHash) =>
        client.getTransactionReceipt({ hash: txHash as Hash })
      )
    );
    receipts.push(...batchReceipts);
    console.error(`  Fetched ${receipts.length}/${txCount} receipts`);
  }

  // Build the trie
  const trie = new Trie();

  for (let i = 0; i < receipts.length; i++) {
    const key = RLP.encode(i);
    const value = rlpEncodeReceipt(receipts[i]);
    await trie.put(key, value);
  }

  // Verify root matches block header
  const computedRoot = "0x" + Buffer.from(trie.root()).toString("hex") as `0x${string}`;
  console.error(`Computed receiptsRoot: ${computedRoot}`);
  console.error(`Expected receiptsRoot: ${block.receiptsRoot}`);

  if (computedRoot.toLowerCase() !== block.receiptsRoot.toLowerCase()) {
    throw new Error(
      `Receipts root mismatch!\n  Computed: ${computedRoot}\n  Expected: ${block.receiptsRoot}`
    );
  }
  console.error("Receipts root verified!");

  // Generate proof for the target transaction index
  const targetKey = RLP.encode(txIndex);
  const proof = await trie.createProof(targetKey);

  const rlpReceipt = rlpEncodeReceipt(receipts[txIndex]);

  return {
    proofNodes: proof,
    rlpReceipt,
    receiptsRoot: computedRoot,
  };
}

// ─────────────────────────────────────────────
//  Find Freeze Log in Receipt
// ─────────────────────────────────────────────

// USDC Blacklisted(address indexed _account)
const BLACKLISTED_TOPIC = "0xffa4e6181777692565cf28528fc88fd1516ea86b56da075235fa575af6a4b855";
// USDT AddedBlackList(address indexed _user)
const ADDED_BLACKLIST_TOPIC = "0x42e160154868087d6bfdc0ca23d96a1c1cfa32f1b72ba9c306f83571124524e";

function findFreezeLogIndex(receipt: TransactionReceipt): number {
  for (let i = 0; i < receipt.logs.length; i++) {
    const topic0 = receipt.logs[i].topics[0]?.toLowerCase();
    if (topic0 === BLACKLISTED_TOPIC.toLowerCase() || topic0 === ADDED_BLACKLIST_TOPIC.toLowerCase()) {
      return i;
    }
  }
  throw new Error("No freeze event (Blacklisted / AddedBlackList) found in receipt");
}

// ─────────────────────────────────────────────
//  Main
// ─────────────────────────────────────────────

async function main() {
  console.error(`\nGenerating MPT proof for tx: ${txHash}`);
  console.error(`RPC: ${rpcUrl}\n`);

  // 1. Fetch the transaction to get block number and index
  const tx = await client.getTransaction({ hash: txHash });
  const blockNumber = tx.blockNumber!;
  const txIndex = tx.transactionIndex!;
  console.error(`Block: ${blockNumber}, TX index: ${txIndex}`);

  // 2. Fetch the receipt
  const receipt = await client.getTransactionReceipt({ hash: txHash });

  // 3. Determine which log is the freeze event
  const logIndex = targetLogIndex ?? findFreezeLogIndex(receipt);
  console.error(`Freeze log index: ${logIndex}`);

  // 4. Get the RLP-encoded block header
  console.error("\nEncoding block header...");
  const rlpBlockHeader = await fetchRlpBlockHeader(blockNumber);

  // Verify header hash matches block hash
  const crypto = await import("node:crypto");
  const { keccak256 } = await import("viem");
  const headerHash = keccak256(rlpBlockHeader);
  const block = await client.getBlock({ blockNumber });

  console.error(`Header hash:   ${headerHash}`);
  console.error(`Expected hash: ${block.hash}`);

  if (headerHash.toLowerCase() !== block.hash!.toLowerCase()) {
    throw new Error(`Block header hash mismatch!\n  Computed: ${headerHash}\n  Expected: ${block.hash}`);
  }
  console.error("Block header hash verified!\n");

  // 5. Build the receipts trie and extract proof
  const { proofNodes, rlpReceipt, receiptsRoot } = await buildReceiptsTrieAndProve(
    blockNumber,
    txIndex
  );

  // 6. Build the fixture output
  const rlpTxIndex = RLP.encode(txIndex);

  const fixture = {
    // Metadata (for human reference, not used by contract)
    meta: {
      txHash,
      blockNumber: Number(blockNumber),
      blockHash: block.hash,
      txIndex,
      logIndex,
      receiptsRoot,
      frozenAddress: receipt.logs[logIndex].topics[1]
        ? "0x" + receipt.logs[logIndex].topics[1]!.slice(26)
        : null,
      token: receipt.logs[logIndex].address,
      timestamp: Number(block.timestamp),
    },

    // Proof data (ABI-encoded as FreezeProof struct for the contract)
    proof: {
      rlpBlockHeader: "0x" + Buffer.from(rlpBlockHeader).toString("hex"),
      rlpReceipt: "0x" + Buffer.from(rlpReceipt).toString("hex"),
      proofNodes: proofNodes.map((n) => "0x" + Buffer.from(n).toString("hex")),
      rlpTxIndex: "0x" + Buffer.from(rlpTxIndex).toString("hex"),
      logIndex,
    },

    // Submission parameters
    submission: {
      sourceChain: 1,
      token: receipt.logs[logIndex].address,
      frozenAddress: receipt.logs[logIndex].topics[1]
        ? "0x" + receipt.logs[logIndex].topics[1]!.slice(26)
        : null,
      amount: 0, // Must be fetched separately (balance at time of freeze)
      blockNumber: Number(blockNumber),
      timestamp: Number(block.timestamp),
      txHash,
    },
  };

  // Output to stdout (pipe to file)
  console.log(JSON.stringify(fixture, null, 2));

  console.error(`\nFixture generated successfully!`);
  console.error(`Proof nodes: ${proofNodes.length}`);
  console.error(`Receipt size: ${rlpReceipt.length} bytes`);
  console.error(`Block header size: ${rlpBlockHeader.length} bytes`);
}

main().catch((err) => {
  console.error("Error:", err.message || err);
  process.exit(1);
});
