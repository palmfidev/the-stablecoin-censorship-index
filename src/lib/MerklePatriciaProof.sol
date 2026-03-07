// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {RLPDecoder} from "./RLPDecoder.sol";

/// @title Merkle-Patricia Trie Proof Verifier
/// @notice Verifies inclusion proofs against Ethereum's Modified Merkle-Patricia Trie.
///         Used to prove that a transaction receipt (containing a freeze event log)
///         exists within a block's receiptsRoot.
library MerklePatriciaProof {
    using RLPDecoder for bytes;

    // ──────────────────────────────────────────────
    //  Errors
    // ──────────────────────────────────────────────

    error InvalidProof();
    error InvalidProofNodeHash();
    error EmptyProof();

    // ──────────────────────────────────────────────
    //  Core verification
    // ──────────────────────────────────────────────

    /// @notice Verify a Merkle-Patricia trie proof.
    /// @param value The expected leaf value (RLP-encoded receipt).
    /// @param encodedPath The RLP-encoded key/path (transaction index in the receipts trie).
    /// @param proof Array of RLP-encoded trie nodes from root to leaf.
    /// @param root The expected trie root (receiptsRoot from the block header).
    /// @return true if the proof is valid.
    function verify(
        bytes memory value,
        bytes memory encodedPath,
        bytes[] memory proof,
        bytes32 root
    ) internal pure returns (bool) {
        if (proof.length == 0) revert EmptyProof();

        // Convert the key to nibbles for path traversal
        bytes memory key = _toNibbles(encodedPath);
        uint256 keyIndex = 0;

        bytes32 expectedHash = root;

        for (uint256 i = 0; i < proof.length; i++) {
            bytes memory node = proof[i];

            // Verify this node hashes to the expected value
            if (keccak256(node) != expectedHash) revert InvalidProofNodeHash();

            // Decode the RLP list that is this trie node
            (RLPDecoder.Item memory nodeItem,) = node.decodeItem(0);
            RLPDecoder.Item[] memory nodeList = node.decodeList(nodeItem.dataOffset, nodeItem.dataLength);

            if (nodeList.length == 17) {
                // Branch node: 16 children + value
                if (keyIndex >= key.length) {
                    // We've consumed the entire key — value is at index 16
                    bytes memory nodeValue = RLPDecoder.slice(node, nodeList[16].dataOffset, nodeList[16].dataLength);
                    return keccak256(nodeValue) == keccak256(value);
                }
                // Follow the child at the nibble index
                uint8 nibble = uint8(key[keyIndex]);
                RLPDecoder.Item memory child = nodeList[nibble];
                if (child.dataLength == 0) revert InvalidProof();

                if (child.dataLength == 32) {
                    expectedHash = RLPDecoder.toBytes32(node, child);
                } else if (child.dataLength < 32) {
                    // Inline node — for the last step, check the value directly
                    // For intermediate steps, the child IS the next node (embedded)
                    if (i == proof.length - 1) {
                        // This shouldn't happen in a well-formed proof with separate nodes
                        revert InvalidProof();
                    }
                    expectedHash = keccak256(RLPDecoder.slice(node, child.dataOffset, child.dataLength));
                }
                keyIndex += 1;
            } else if (nodeList.length == 2) {
                // Extension or Leaf node
                bytes memory nodePath = _toNibbles(
                    RLPDecoder.slice(node, nodeList[0].dataOffset, nodeList[0].dataLength)
                );

                // First nibble of HP-encoded path contains flags:
                // prefix 0 = extension, even number of nibbles remaining
                // prefix 1 = extension, odd number of nibbles remaining
                // prefix 2 = leaf, even number of nibbles remaining
                // prefix 3 = leaf, odd number of nibbles remaining
                uint8 hpPrefix = uint8(nodePath[0]);
                bool isLeaf = hpPrefix >= 2;
                uint256 pathOffset = (hpPrefix % 2 == 0) ? 2 : 1; // Skip prefix nibble(s)

                uint256 sharedLen = nodePath.length - pathOffset;

                // Verify the shared nibbles match our key
                for (uint256 j = 0; j < sharedLen; j++) {
                    if (keyIndex + j >= key.length) revert InvalidProof();
                    if (nodePath[pathOffset + j] != key[keyIndex + j]) revert InvalidProof();
                }
                keyIndex += sharedLen;

                if (isLeaf) {
                    // Leaf node — the second item is the value
                    if (keyIndex != key.length) revert InvalidProof();
                    bytes memory leafValue = RLPDecoder.slice(node, nodeList[1].dataOffset, nodeList[1].dataLength);
                    return keccak256(leafValue) == keccak256(value);
                } else {
                    // Extension node — second item is hash of the next node
                    RLPDecoder.Item memory nextNode = nodeList[1];
                    if (nextNode.dataLength == 32) {
                        expectedHash = RLPDecoder.toBytes32(node, nextNode);
                    } else {
                        expectedHash = keccak256(
                            RLPDecoder.slice(node, nextNode.dataOffset, nextNode.dataLength)
                        );
                    }
                }
            } else {
                revert InvalidProof();
            }
        }

        revert InvalidProof();
    }

    // ──────────────────────────────────────────────
    //  Helpers
    // ──────────────────────────────────────────────

    /// @notice Convert bytes to nibbles (each byte becomes two nibbles).
    function _toNibbles(bytes memory data) private pure returns (bytes memory nibbles) {
        nibbles = new bytes(data.length * 2);
        for (uint256 i = 0; i < data.length; i++) {
            nibbles[i * 2] = bytes1(uint8(data[i]) >> 4);
            nibbles[i * 2 + 1] = bytes1(uint8(data[i]) & 0x0f);
        }
    }
}
