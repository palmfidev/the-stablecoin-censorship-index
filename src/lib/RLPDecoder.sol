// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title RLP Decoder
/// @notice Minimal RLP decoding library for Ethereum receipt/trie proof verification.
///         Supports decoding items from RLP-encoded bytes, including nested lists.
library RLPDecoder {
    /// @notice An RLP-decoded item: a slice of the original bytes.
    struct Item {
        uint256 dataOffset; // Start of the item's data (past the prefix)
        uint256 dataLength; // Length of the item's data
    }

    // ──────────────────────────────────────────────
    //  Errors
    // ──────────────────────────────────────────────

    error InvalidRLPPrefix();
    error InputTooShort();

    // ──────────────────────────────────────────────
    //  Core decoding
    // ──────────────────────────────────────────────

    /// @notice Decode the RLP item starting at `offset` within `data`.
    /// @return item The decoded item (data offset and length within `data`).
    /// @return consumed Total bytes consumed (prefix + data), so the next item starts at offset + consumed.
    function decodeItem(bytes memory data, uint256 offset)
        internal
        pure
        returns (Item memory item, uint256 consumed)
    {
        if (offset >= data.length) revert InputTooShort();

        uint8 prefix = uint8(data[offset]);

        if (prefix <= 0x7f) {
            // Single byte, value is the byte itself
            item.dataOffset = offset;
            item.dataLength = 1;
            consumed = 1;
        } else if (prefix <= 0xb7) {
            // Short string: 0-55 bytes
            uint256 length = uint256(prefix) - 0x80;
            item.dataOffset = offset + 1;
            item.dataLength = length;
            consumed = 1 + length;
        } else if (prefix <= 0xbf) {
            // Long string: length of length follows
            uint256 lenOfLen = uint256(prefix) - 0xb7;
            uint256 length = _readUint(data, offset + 1, lenOfLen);
            item.dataOffset = offset + 1 + lenOfLen;
            item.dataLength = length;
            consumed = 1 + lenOfLen + length;
        } else if (prefix <= 0xf7) {
            // Short list: 0-55 bytes of list content
            uint256 length = uint256(prefix) - 0xc0;
            item.dataOffset = offset + 1;
            item.dataLength = length;
            consumed = 1 + length;
        } else {
            // Long list: length of length follows
            uint256 lenOfLen = uint256(prefix) - 0xf7;
            uint256 length = _readUint(data, offset + 1, lenOfLen);
            item.dataOffset = offset + 1 + lenOfLen;
            item.dataLength = length;
            consumed = 1 + lenOfLen + length;
        }

        if (item.dataOffset + item.dataLength > data.length) revert InputTooShort();
    }

    /// @notice Decode all items in an RLP list. The input should be positioned at the start
    ///         of the list's content (past the list prefix).
    function decodeList(bytes memory data, uint256 offset, uint256 length)
        internal
        pure
        returns (Item[] memory items)
    {
        // First pass: count items
        uint256 count = 0;
        uint256 cursor = offset;
        uint256 end = offset + length;
        while (cursor < end) {
            (, uint256 consumed) = decodeItem(data, cursor);
            cursor += consumed;
            count++;
        }

        // Second pass: populate array
        items = new Item[](count);
        cursor = offset;
        for (uint256 i = 0; i < count; i++) {
            (Item memory item, uint256 consumed) = decodeItem(data, cursor);
            items[i] = item;
            cursor += consumed;
        }
    }

    // ──────────────────────────────────────────────
    //  Helpers
    // ──────────────────────────────────────────────

    /// @notice Extract a slice of bytes from `data`.
    function slice(bytes memory data, uint256 offset, uint256 length)
        internal
        pure
        returns (bytes memory result)
    {
        result = new bytes(length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = data[offset + i];
        }
    }

    /// @notice Decode an RLP item as a bytes32 (left-padded if shorter).
    function toBytes32(bytes memory data, Item memory item) internal pure returns (bytes32 result) {
        uint256 len = item.dataLength;
        if (len > 32) len = 32;
        uint256 start = item.dataOffset;
        assembly {
            result := mload(add(add(data, 0x20), start))
        }
        // Right-shift to left-pad if data is shorter than 32 bytes
        if (len < 32) {
            result = result >> ((32 - len) * 8) << ((32 - len) * 8);
        }
    }

    /// @notice Decode an RLP item as a uint256.
    function toUint256(bytes memory data, Item memory item) internal pure returns (uint256) {
        if (item.dataLength == 0) return 0;
        return _readUint(data, item.dataOffset, item.dataLength);
    }

    /// @notice Decode an RLP item as an address (last 20 bytes).
    function toAddress(bytes memory data, Item memory item) internal pure returns (address) {
        if (item.dataLength == 0) return address(0);
        return address(uint160(toUint256(data, item)));
    }

    /// @notice Read `length` bytes from `data` at `offset` as a big-endian uint256.
    function _readUint(bytes memory data, uint256 offset, uint256 length) private pure returns (uint256 result) {
        if (offset + length > data.length) revert InputTooShort();
        for (uint256 i = 0; i < length; i++) {
            result = (result << 8) | uint256(uint8(data[offset + i]));
        }
    }
}
