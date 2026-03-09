// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {RLPDecoder} from "./lib/RLPDecoder.sol";
import {MerklePatriciaProof} from "./lib/MerklePatriciaProof.sol";

/// @title The Stablecoin Censorship Index
/// @notice Immutable, append-only registry of USDC and USDT freeze events.
///         Anyone can submit a freeze with a valid Merkle proof. No one — including
///         the deployer — can delete or modify records once written.
contract FreezeRegistry {
    using RLPDecoder for bytes;

    // ──────────────────────────────────────────────
    //  Constants
    // ──────────────────────────────────────────────

    /// @notice Base L1Block precompile address (OP Stack standard).
    address constant L1_BLOCK = 0x4200000000000000000000000000000000000015;

    /// @notice USDC Blacklisted(address indexed account)
    bytes32 constant USDC_BLACKLISTED_SIG = keccak256("Blacklisted(address)");

    /// @notice USDT AddedBlackList(address indexed _user)
    bytes32 constant USDT_ADDED_BLACKLIST_SIG = keccak256("AddedBlackList(address)");

    // ──────────────────────────────────────────────
    //  Types
    // ──────────────────────────────────────────────

    struct FreezeRecord {
        uint64 sourceChain; // EIP-155 chain ID (1 = Ethereum, etc.)
        address token; // Token contract that issued the freeze (USDC or USDT)
        address frozenAddress; // The wallet that was frozen
        uint256 amount; // Token balance at time of freeze
        uint256 blockNumber; // Source chain block number
        uint256 timestamp; // Source chain block timestamp
        bytes32 txHash; // Source chain transaction hash
        address submitter; // Who submitted this record
    }

    /// @notice Proof data submitted alongside a freeze record.
    struct FreezeProof {
        bytes rlpBlockHeader; // RLP-encoded L1 block header
        bytes rlpReceipt; // RLP-encoded transaction receipt
        bytes[] proofNodes; // MPT proof nodes (root → leaf)
        bytes rlpTxIndex; // RLP-encoded transaction index (key in receipts trie)
        uint256 logIndex; // Index of the freeze log within the receipt
    }

    // ──────────────────────────────────────────────
    //  Events
    // ──────────────────────────────────────────────

    event FreezeRecorded(
        uint256 indexed id,
        uint64 indexed sourceChain,
        address indexed frozenAddress,
        address token,
        uint256 amount,
        uint256 blockNumber,
        uint256 timestamp,
        bytes32 txHash,
        address submitter
    );

    event BackfillLocked();
    event L1BlockHashStored(uint256 indexed blockNumber, bytes32 blockHash);

    // ──────────────────────────────────────────────
    //  Errors
    // ──────────────────────────────────────────────

    error DuplicateFreeze(bytes32 freezeHash);
    error BackfillAlreadyLocked();
    error BackfillIsLocked();
    error NotOwner();
    error UnknownToken(address token);
    error BlockHashNotAvailable();
    error BlockHashMismatch();
    error InvalidBlockHeader();
    error InvalidReceiptProof();
    error UnknownFreezeEventSignature();
    error FrozenAddressMismatch();
    error TokenAddressMismatch();
    error BlockNumberMismatch();

    // ──────────────────────────────────────────────
    //  State
    // ──────────────────────────────────────────────

    /// @notice All freeze records, in order of submission.
    FreezeRecord[] public freezes;

    /// @notice Tracks which freezes have already been recorded (prevents duplicates).
    mapping(bytes32 => bool) public recorded;

    /// @notice Known token contracts that can issue freezes.
    mapping(address => bool) public knownTokens;

    /// @notice Cached L1 block hashes. Anyone can store these; once stored, available forever.
    mapping(uint256 => bytes32) public l1BlockHashes;

    /// @notice Deployer address — only used for historical backfill.
    address public immutable owner;

    /// @notice Once true, the owner backfill path is permanently disabled.
    bool public backfillLocked;

    // ──────────────────────────────────────────────
    //  Constructor
    // ──────────────────────────────────────────────

    constructor(address[] memory _knownTokens) {
        owner = msg.sender;
        for (uint256 i = 0; i < _knownTokens.length; i++) {
            knownTokens[_knownTokens[i]] = true;
        }
    }

    // ──────────────────────────────────────────────
    //  L1 Block Hash Cache
    // ──────────────────────────────────────────────

    /// @notice Store the current L1 block hash for future proof verification.
    ///         Anyone can call this. Must be called within 256 L1 blocks of the target.
    ///         Once stored, the hash is available forever for proof verification.
    function storeCurrentL1BlockHash() external {
        (uint256 blockNumber, bytes32 blockHash) = _getCurrentL1Block();
        if (blockHash == bytes32(0)) revert BlockHashNotAvailable();
        l1BlockHashes[blockNumber] = blockHash;
        emit L1BlockHashStored(blockNumber, blockHash);
    }

    // ──────────────────────────────────────────────
    //  Public: Proof-verified submission
    // ──────────────────────────────────────────────

    /// @notice Submit a freeze record with a Merkle proof of the source chain event.
    ///         Anyone can call this. The proof is verified on-chain.
    function submitFreeze(
        uint64 sourceChain,
        address token,
        address frozenAddress,
        uint256 amount,
        uint256 blockNumber,
        uint256 timestamp,
        bytes32 txHash,
        bytes calldata proofData
    ) external {
        if (!knownTokens[token]) revert UnknownToken(token);

        FreezeProof memory proof = abi.decode(proofData, (FreezeProof));
        _verifyProof(sourceChain, token, frozenAddress, blockNumber, proof);

        _record(sourceChain, token, frozenAddress, amount, blockNumber, timestamp, txHash);
    }

    // ──────────────────────────────────────────────
    //  Owner-only: Historical backfill
    // ──────────────────────────────────────────────

    struct BackfillEntry {
        uint64 sourceChain;
        address token;
        address frozenAddress;
        uint256 amount;
        uint256 blockNumber;
        uint256 timestamp;
        bytes32 txHash;
    }

    /// @notice Batch-submit historical freeze records without proof verification.
    ///         Only callable by deployer before backfill is locked.
    function batchSubmitHistorical(BackfillEntry[] calldata entries) external {
        if (msg.sender != owner) revert NotOwner();
        if (backfillLocked) revert BackfillIsLocked();

        uint256 len = entries.length;
        for (uint256 i = 0; i < len; i++) {
            BackfillEntry calldata e = entries[i];
            if (!knownTokens[e.token]) revert UnknownToken(e.token);
            _record(e.sourceChain, e.token, e.frozenAddress, e.amount, e.blockNumber, e.timestamp, e.txHash);
        }
    }

    /// @notice Permanently disable the historical backfill path. One-way, irreversible.
    function lockBackfill() external {
        if (msg.sender != owner) revert NotOwner();
        if (backfillLocked) revert BackfillAlreadyLocked();
        backfillLocked = true;
        emit BackfillLocked();
    }

    // ──────────────────────────────────────────────
    //  Views
    // ──────────────────────────────────────────────

    /// @notice Total number of recorded freezes.
    function totalFreezes() external view returns (uint256) {
        return freezes.length;
    }

    /// @notice Retrieve a page of freeze records.
    function getFreezes(uint256 offset, uint256 limit) external view returns (FreezeRecord[] memory results) {
        uint256 total = freezes.length;
        if (offset >= total) return new FreezeRecord[](0);

        uint256 end = offset + limit;
        if (end > total) end = total;
        uint256 count = end - offset;

        results = new FreezeRecord[](count);
        for (uint256 i = 0; i < count; i++) {
            results[i] = freezes[offset + i];
        }
    }

    // ──────────────────────────────────────────────
    //  Internal: Proof Verification
    // ──────────────────────────────────────────────

    function _verifyProof(
        uint64, /* sourceChain */
        address token,
        address frozenAddress,
        uint256 blockNumber,
        FreezeProof memory proof
    ) internal view {
        // 1. Verify block header hash matches a known L1 block hash
        bytes32 headerHash = keccak256(proof.rlpBlockHeader);
        bytes32 storedHash = l1BlockHashes[blockNumber];
        if (storedHash == bytes32(0)) revert BlockHashNotAvailable();
        if (headerHash != storedHash) revert BlockHashMismatch();

        // 2. Extract receiptsRoot from the block header (4th item in the RLP list)
        bytes32 receiptsRoot = _extractReceiptsRoot(proof.rlpBlockHeader);

        // 3. Verify the receipt exists in the receipts trie via MPT proof
        bool valid = MerklePatriciaProof.verify(proof.rlpReceipt, proof.rlpTxIndex, proof.proofNodes, receiptsRoot);
        if (!valid) revert InvalidReceiptProof();

        // 4. Extract and validate the freeze log from the receipt
        _validateFreezeLog(proof.rlpReceipt, proof.logIndex, token, frozenAddress);
    }

    /// @notice Extract the receiptsRoot from an RLP-encoded block header.
    ///         The receiptsRoot is the 6th item (index 5) in the header list.
    function _extractReceiptsRoot(bytes memory rlpHeader) internal pure returns (bytes32) {
        (RLPDecoder.Item memory headerItem,) = rlpHeader.decodeItem(0);
        RLPDecoder.Item[] memory headerFields = rlpHeader.decodeList(headerItem.dataOffset, headerItem.dataLength);

        // Block header fields: parentHash, uncleHash, coinbase, stateRoot, txRoot, receiptsRoot, ...
        if (headerFields.length < 6) revert InvalidBlockHeader();
        return RLPDecoder.toBytes32(rlpHeader, headerFields[5]);
    }

    /// @notice Validate that a freeze log exists at the given index in the receipt.
    function _validateFreezeLog(
        bytes memory rlpReceipt,
        uint256 logIndex,
        address expectedToken,
        address expectedFrozenAddress
    ) internal pure {
        // EIP-2718: typed receipts have a type prefix byte (< 0x80) before the RLP payload.
        // Legacy receipts start with an RLP list prefix (>= 0xc0).
        uint256 rlpOffset = 0;
        if (rlpReceipt.length > 0 && uint8(rlpReceipt[0]) < 0x80) {
            rlpOffset = 1; // skip type byte
        }

        // Decode receipt: [postStateOrStatus, cumulativeGasUsed, logsBloom, logs]
        (RLPDecoder.Item memory receiptItem,) = rlpReceipt.decodeItem(rlpOffset);
        RLPDecoder.Item[] memory receiptFields = rlpReceipt.decodeList(receiptItem.dataOffset, receiptItem.dataLength);

        // logs is the 4th field (index 3)
        RLPDecoder.Item memory logsItem = receiptFields[3];
        RLPDecoder.Item[] memory logs = rlpReceipt.decodeList(logsItem.dataOffset, logsItem.dataLength);

        // Get the specific log
        RLPDecoder.Item memory logItem = logs[logIndex];
        RLPDecoder.Item[] memory logFields = rlpReceipt.decodeList(logItem.dataOffset, logItem.dataLength);

        // Log structure: [address, [topic0, topic1, ...], data]
        address logAddress = RLPDecoder.toAddress(rlpReceipt, logFields[0]);
        if (logAddress != expectedToken) revert TokenAddressMismatch();

        // Decode topics list
        RLPDecoder.Item[] memory topics = rlpReceipt.decodeList(logFields[1].dataOffset, logFields[1].dataLength);

        // topic0 = event signature — pin each signature to the correct token
        bytes32 eventSig = RLPDecoder.toBytes32(rlpReceipt, topics[0]);
        if (expectedToken == 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48) {
            // USDC must use Blacklisted(address)
            if (eventSig != USDC_BLACKLISTED_SIG) revert UnknownFreezeEventSignature();
        } else if (expectedToken == 0xdAC17F958D2ee523a2206206994597C13D831ec7) {
            // USDT must use AddedBlackList(address)
            if (eventSig != USDT_ADDED_BLACKLIST_SIG) revert UnknownFreezeEventSignature();
        } else {
            revert UnknownFreezeEventSignature();
        }

        // topic1 = frozen address (for indexed address params, left-padded to 32 bytes)
        address frozenAddr = address(uint160(uint256(RLPDecoder.toBytes32(rlpReceipt, topics[1]))));
        if (frozenAddr != expectedFrozenAddress) revert FrozenAddressMismatch();
    }

    // ──────────────────────────────────────────────
    //  Internal: L1 Block Access
    // ──────────────────────────────────────────────

    /// @notice Read the current L1 block number and hash from Base's L1Block precompile.
    function _getCurrentL1Block() internal view returns (uint256 blockNumber, bytes32 blockHash) {
        // L1Block.number() selector: 0x8381f58a
        (bool success, bytes memory data) = L1_BLOCK.staticcall(abi.encodeWithSignature("number()"));
        if (!success || data.length < 32) revert BlockHashNotAvailable();
        blockNumber = abi.decode(data, (uint256));

        // L1Block.hash() selector: 0x09bd5a60
        (success, data) = L1_BLOCK.staticcall(abi.encodeWithSignature("hash()"));
        if (!success || data.length < 32) revert BlockHashNotAvailable();
        blockHash = abi.decode(data, (bytes32));
    }

    // ──────────────────────────────────────────────
    //  Internal: Record Storage
    // ──────────────────────────────────────────────

    function _record(
        uint64 sourceChain,
        address token,
        address frozenAddress,
        uint256 amount,
        uint256 blockNumber,
        uint256 timestamp,
        bytes32 txHash
    ) internal {
        bytes32 freezeHash = keccak256(abi.encodePacked(sourceChain, token, frozenAddress, txHash));
        if (recorded[freezeHash]) revert DuplicateFreeze(freezeHash);

        recorded[freezeHash] = true;

        uint256 id = freezes.length;
        freezes.push(
            FreezeRecord({
                sourceChain: sourceChain,
                token: token,
                frozenAddress: frozenAddress,
                amount: amount,
                blockNumber: blockNumber,
                timestamp: timestamp,
                txHash: txHash,
                submitter: msg.sender
            })
        );

        emit FreezeRecorded(id, sourceChain, frozenAddress, token, amount, blockNumber, timestamp, txHash, msg.sender);
    }
}
