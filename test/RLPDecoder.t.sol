// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {RLPDecoder} from "../src/lib/RLPDecoder.sol";

/// @dev Helper to make library calls external so vm.expectRevert works
contract RLPDecoderHarness {
    using RLPDecoder for bytes;

    function decodeItem(bytes calldata data, uint256 offset) external pure returns (RLPDecoder.Item memory, uint256) {
        return data.decodeItem(offset);
    }
}

contract RLPDecoderTest is Test {
    using RLPDecoder for bytes;

    RLPDecoderHarness harness;

    function setUp() public {
        harness = new RLPDecoderHarness();
    }

    // ──────────────────────────────────────────────
    //  Single byte (0x00..0x7f)
    // ──────────────────────────────────────────────

    function test_decodeSingleByte() public pure {
        bytes memory data = hex"42"; // 'B'
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataOffset, 0);
        assertEq(item.dataLength, 1);
        assertEq(consumed, 1);
        assertEq(uint8(data[item.dataOffset]), 0x42);
    }

    function test_decodeSingleByteZero() public pure {
        bytes memory data = hex"00";
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataOffset, 0);
        assertEq(item.dataLength, 1);
        assertEq(consumed, 1);
    }

    // ──────────────────────────────────────────────
    //  Short string (0x80..0xb7)
    // ──────────────────────────────────────────────

    function test_decodeEmptyString() public pure {
        bytes memory data = hex"80"; // empty string
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataOffset, 1);
        assertEq(item.dataLength, 0);
        assertEq(consumed, 1);
    }

    function test_decodeShortString() public pure {
        // "dog" = 0x83 + "dog"
        bytes memory data = hex"83646f67";
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataOffset, 1);
        assertEq(item.dataLength, 3);
        assertEq(consumed, 4);

        bytes memory result = RLPDecoder.slice(data, item.dataOffset, item.dataLength);
        assertEq(keccak256(result), keccak256("dog"));
    }

    function test_decode20ByteAddress() public pure {
        // 20-byte address: 0x94 + 20 bytes
        bytes memory data = hex"94A0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48";
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataLength, 20);
        assertEq(consumed, 21);

        address addr = RLPDecoder.toAddress(data, item);
        assertEq(addr, 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48);
    }

    function test_decode32ByteHash() public pure {
        // 32-byte hash: 0xa0 + 32 bytes
        bytes memory data = hex"a013dda66cd611a26f39e04e344fa3be5f4b1ae7ffb89af5253690f1877bb667fc";
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataLength, 32);
        assertEq(consumed, 33);

        bytes32 hash = RLPDecoder.toBytes32(data, item);
        assertEq(hash, bytes32(0x13dda66cd611a26f39e04e344fa3be5f4b1ae7ffb89af5253690f1877bb667fc));
    }

    // ──────────────────────────────────────────────
    //  Short list (0xc0..0xf7)
    // ──────────────────────────────────────────────

    function test_decodeEmptyList() public pure {
        bytes memory data = hex"c0"; // empty list
        (RLPDecoder.Item memory item, uint256 consumed) = data.decodeItem(0);

        assertEq(item.dataOffset, 1);
        assertEq(item.dataLength, 0);
        assertEq(consumed, 1);
    }

    function test_decodeShortList() public pure {
        // ["cat", "dog"] = c8 83 636174 83 646f67
        bytes memory data = hex"c88363617483646f67";
        (RLPDecoder.Item memory item,) = data.decodeItem(0);

        RLPDecoder.Item[] memory items = data.decodeList(item.dataOffset, item.dataLength);
        assertEq(items.length, 2);

        bytes memory cat = RLPDecoder.slice(data, items[0].dataOffset, items[0].dataLength);
        bytes memory dog = RLPDecoder.slice(data, items[1].dataOffset, items[1].dataLength);
        assertEq(keccak256(cat), keccak256("cat"));
        assertEq(keccak256(dog), keccak256("dog"));
    }

    // ──────────────────────────────────────────────
    //  Integer decoding
    // ──────────────────────────────────────────────

    function test_toUint256_singleByte() public pure {
        bytes memory data = hex"05";
        (RLPDecoder.Item memory item,) = data.decodeItem(0);

        assertEq(RLPDecoder.toUint256(data, item), 5);
    }

    function test_toUint256_twoByte() public pure {
        // 1024 = 0x0400 → 0x82 0x04 0x00
        bytes memory data = hex"820400";
        (RLPDecoder.Item memory item,) = data.decodeItem(0);

        assertEq(RLPDecoder.toUint256(data, item), 1024);
    }

    function test_toUint256_emptyIsZero() public pure {
        bytes memory data = hex"80"; // empty string = 0
        (RLPDecoder.Item memory item,) = data.decodeItem(0);

        assertEq(RLPDecoder.toUint256(data, item), 0);
    }

    // ──────────────────────────────────────────────
    //  Nested structures
    // ──────────────────────────────────────────────

    function test_decodeNestedList() public pure {
        // [[], "dog"] = c5 c0 83 646f67
        bytes memory data = hex"c5c083646f67";
        (RLPDecoder.Item memory item,) = data.decodeItem(0);

        RLPDecoder.Item[] memory items = data.decodeList(item.dataOffset, item.dataLength);
        assertEq(items.length, 2);

        // First item is an empty list
        assertEq(items[0].dataLength, 0);

        // Second item is "dog"
        bytes memory dog = RLPDecoder.slice(data, items[1].dataOffset, items[1].dataLength);
        assertEq(keccak256(dog), keccak256("dog"));
    }

    function test_decodeMultipleItemsAtOffset() public pure {
        // Two consecutive items: 0x83 "cat" 0x83 "dog"
        bytes memory data = hex"8363617483646f67";

        (RLPDecoder.Item memory item1, uint256 consumed1) = data.decodeItem(0);
        assertEq(consumed1, 4);

        (RLPDecoder.Item memory item2, uint256 consumed2) = data.decodeItem(consumed1);
        assertEq(consumed2, 4);

        bytes memory cat = RLPDecoder.slice(data, item1.dataOffset, item1.dataLength);
        bytes memory dog = RLPDecoder.slice(data, item2.dataOffset, item2.dataLength);
        assertEq(keccak256(cat), keccak256("cat"));
        assertEq(keccak256(dog), keccak256("dog"));
    }

    // ──────────────────────────────────────────────
    //  Error cases
    // ──────────────────────────────────────────────

    function test_revert_inputTooShort() public {
        bytes memory data = hex"83"; // claims 3-byte string but no data follows

        vm.expectRevert(RLPDecoder.InputTooShort.selector);
        harness.decodeItem(data, 0);
    }

    function test_revert_offsetBeyondData() public {
        bytes memory data = hex"80";

        vm.expectRevert(RLPDecoder.InputTooShort.selector);
        harness.decodeItem(data, 5);
    }

    // ──────────────────────────────────────────────
    //  toBytes32 padding behavior
    // ──────────────────────────────────────────────

    function test_toBytes32_shortValue() public pure {
        // 1 byte value: 0x01 → should be left-padded to bytes32
        bytes memory data = hex"01";
        (RLPDecoder.Item memory item,) = data.decodeItem(0);

        bytes32 result = RLPDecoder.toBytes32(data, item);
        assertEq(result, bytes32(uint256(1) << 248));
    }
}
