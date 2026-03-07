// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {FreezeRegistry} from "../src/FreezeRegistry.sol";

contract FreezeRegistryTest is Test {
    FreezeRegistry public registry;

    // Known tokens (mainnet addresses)
    address constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address constant USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;

    // Real freeze event fixture (USDC, block 24580016, Mar 3 2026)
    address constant FROZEN_ADDR = 0x12c353bB5Dad2083D93b11b2debA72c01200D63e;
    uint64 constant SOURCE_CHAIN = 1; // Ethereum mainnet
    uint256 constant FREEZE_AMOUNT = 3545354889; // ~3,545 USDC
    uint256 constant FREEZE_BLOCK = 24580016;
    uint256 constant FREEZE_TIMESTAMP = 1772578103;
    bytes32 constant FREEZE_TX_HASH = 0x747becf018f258d499ee191ed9154dc6432c5277476d33720f2cc2e0ad33d764;
    bytes32 constant FREEZE_BLOCK_HASH = 0x13dda66cd611a26f39e04e344fa3be5f4b1ae7ffb89af5253690f1877bb667fc;

    // Test actors
    address deployer = address(this);
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        address[] memory tokens = new address[](2);
        tokens[0] = USDC;
        tokens[1] = USDT;
        registry = new FreezeRegistry(tokens);
    }

    // ──────────────────────────────────────────────
    //  Constructor
    // ──────────────────────────────────────────────

    function test_constructor_setsOwner() public view {
        assertEq(registry.owner(), deployer);
    }

    function test_constructor_registersKnownTokens() public view {
        assertTrue(registry.knownTokens(USDC));
        assertTrue(registry.knownTokens(USDT));
        assertFalse(registry.knownTokens(address(0xdead)));
    }

    function test_constructor_startsEmpty() public view {
        assertEq(registry.totalFreezes(), 0);
        assertFalse(registry.backfillLocked());
    }

    // ──────────────────────────────────────────────
    //  Historical Backfill
    // ──────────────────────────────────────────────

    function test_backfill_singleEntry() public {
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = FreezeRegistry.BackfillEntry({
            sourceChain: SOURCE_CHAIN,
            token: USDC,
            frozenAddress: FROZEN_ADDR,
            amount: FREEZE_AMOUNT,
            blockNumber: FREEZE_BLOCK,
            timestamp: FREEZE_TIMESTAMP,
            txHash: FREEZE_TX_HASH
        });

        registry.batchSubmitHistorical(entries);

        assertEq(registry.totalFreezes(), 1);

        (
            uint64 chain,
            address token,
            address frozen,
            uint256 amount,
            uint256 blockNum,
            uint256 ts,
            bytes32 txHash,
            address submitter
        ) = registry.freezes(0);

        assertEq(chain, SOURCE_CHAIN);
        assertEq(token, USDC);
        assertEq(frozen, FROZEN_ADDR);
        assertEq(amount, FREEZE_AMOUNT);
        assertEq(blockNum, FREEZE_BLOCK);
        assertEq(ts, FREEZE_TIMESTAMP);
        assertEq(txHash, FREEZE_TX_HASH);
        assertEq(submitter, deployer);
    }

    function test_backfill_batchMultipleEntries() public {
        uint256 batchSize = 10;
        FreezeRegistry.BackfillEntry[] memory entries = _makeBatch(batchSize);

        registry.batchSubmitHistorical(entries);

        assertEq(registry.totalFreezes(), batchSize);
    }

    function test_backfill_emitsEvent() public {
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(USDC, address(0x1), 100, 1000, 1000000, keccak256("tx1"));

        vm.expectEmit(true, true, true, true);
        emit FreezeRegistry.FreezeRecorded(
            0, SOURCE_CHAIN, address(0x1), USDC, 100, 1000, 1000000, keccak256("tx1"), deployer
        );

        registry.batchSubmitHistorical(entries);
    }

    function test_backfill_revertNotOwner() public {
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);

        vm.prank(alice);
        vm.expectRevert(FreezeRegistry.NotOwner.selector);
        registry.batchSubmitHistorical(entries);
    }

    function test_backfill_revertWhenLocked() public {
        registry.lockBackfill();

        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);

        vm.expectRevert(FreezeRegistry.BackfillIsLocked.selector);
        registry.batchSubmitHistorical(entries);
    }

    function test_backfill_revertUnknownToken() public {
        address fakeToken = address(0xbad);

        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(fakeToken, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);

        vm.expectRevert(abi.encodeWithSelector(FreezeRegistry.UnknownToken.selector, fakeToken));
        registry.batchSubmitHistorical(entries);
    }

    // ──────────────────────────────────────────────
    //  Lock Backfill
    // ──────────────────────────────────────────────

    function test_lockBackfill_success() public {
        vm.expectEmit();
        emit FreezeRegistry.BackfillLocked();

        registry.lockBackfill();

        assertTrue(registry.backfillLocked());
    }

    function test_lockBackfill_revertNotOwner() public {
        vm.prank(alice);
        vm.expectRevert(FreezeRegistry.NotOwner.selector);
        registry.lockBackfill();
    }

    function test_lockBackfill_revertAlreadyLocked() public {
        registry.lockBackfill();

        vm.expectRevert(FreezeRegistry.BackfillAlreadyLocked.selector);
        registry.lockBackfill();
    }

    function test_lockBackfill_isPermanent() public {
        // Backfill some entries, lock, then verify no more can be added
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(USDC, address(0x1), 100, 1000, 1000000, keccak256("tx1"));
        registry.batchSubmitHistorical(entries);

        registry.lockBackfill();

        entries[0] = _makeEntry(USDC, address(0x2), 200, 2000, 2000000, keccak256("tx2"));
        vm.expectRevert(FreezeRegistry.BackfillIsLocked.selector);
        registry.batchSubmitHistorical(entries);

        // Original entry still exists
        assertEq(registry.totalFreezes(), 1);
    }

    // ──────────────────────────────────────────────
    //  Duplicate Detection
    // ──────────────────────────────────────────────

    function test_duplicate_revertOnSameFreeze() public {
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);

        registry.batchSubmitHistorical(entries);

        bytes32 expectedHash = keccak256(abi.encodePacked(SOURCE_CHAIN, USDC, FROZEN_ADDR, FREEZE_TX_HASH));

        vm.expectRevert(abi.encodeWithSelector(FreezeRegistry.DuplicateFreeze.selector, expectedHash));
        registry.batchSubmitHistorical(entries);
    }

    function test_duplicate_differentTxHashAllowed() public {
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);

        entries[0] = _makeEntry(USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, keccak256("tx1"));
        registry.batchSubmitHistorical(entries);

        entries[0] = _makeEntry(USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, keccak256("tx2"));
        registry.batchSubmitHistorical(entries);

        assertEq(registry.totalFreezes(), 2);
    }

    function test_duplicate_sameAddressDifferentTokenAllowed() public {
        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);

        entries[0] = _makeEntry(USDC, FROZEN_ADDR, 100, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);
        registry.batchSubmitHistorical(entries);

        entries[0] = _makeEntry(USDT, FROZEN_ADDR, 200, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);
        registry.batchSubmitHistorical(entries);

        assertEq(registry.totalFreezes(), 2);
    }

    // ──────────────────────────────────────────────
    //  View Functions
    // ──────────────────────────────────────────────

    function test_totalFreezes() public {
        assertEq(registry.totalFreezes(), 0);

        _backfillN(5);
        assertEq(registry.totalFreezes(), 5);

        _backfillN(3);
        assertEq(registry.totalFreezes(), 8);
    }

    function test_getFreezes_fullPage() public {
        _backfillN(10);

        FreezeRegistry.FreezeRecord[] memory results = registry.getFreezes(0, 10);
        assertEq(results.length, 10);

        // Verify ordering
        for (uint256 i = 0; i < 10; i++) {
            assertEq(results[i].blockNumber, i + 1);
        }
    }

    function test_getFreezes_pagination() public {
        _backfillN(10);

        // First page
        FreezeRegistry.FreezeRecord[] memory page1 = registry.getFreezes(0, 3);
        assertEq(page1.length, 3);
        assertEq(page1[0].blockNumber, 1);
        assertEq(page1[2].blockNumber, 3);

        // Second page
        FreezeRegistry.FreezeRecord[] memory page2 = registry.getFreezes(3, 3);
        assertEq(page2.length, 3);
        assertEq(page2[0].blockNumber, 4);

        // Last page (partial)
        FreezeRegistry.FreezeRecord[] memory lastPage = registry.getFreezes(8, 5);
        assertEq(lastPage.length, 2); // Only 2 remaining
    }

    function test_getFreezes_offsetBeyondTotal() public {
        _backfillN(5);

        FreezeRegistry.FreezeRecord[] memory results = registry.getFreezes(100, 10);
        assertEq(results.length, 0);
    }

    function test_getFreezes_emptyRegistry() public view {
        FreezeRegistry.FreezeRecord[] memory results = registry.getFreezes(0, 10);
        assertEq(results.length, 0);
    }

    function test_recorded_mapping() public {
        bytes32 freezeHash = keccak256(abi.encodePacked(SOURCE_CHAIN, USDC, FROZEN_ADDR, FREEZE_TX_HASH));

        assertFalse(registry.recorded(freezeHash));

        FreezeRegistry.BackfillEntry[] memory entries = new FreezeRegistry.BackfillEntry[](1);
        entries[0] = _makeEntry(USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH);
        registry.batchSubmitHistorical(entries);

        assertTrue(registry.recorded(freezeHash));
    }

    // ──────────────────────────────────────────────
    //  submitFreeze (proof-verified path)
    // ──────────────────────────────────────────────

    function test_submitFreeze_revertUnknownToken() public {
        address fakeToken = address(0xbad);

        vm.expectRevert(abi.encodeWithSelector(FreezeRegistry.UnknownToken.selector, fakeToken));
        registry.submitFreeze(
            SOURCE_CHAIN, fakeToken, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH, ""
        );
    }

    function test_submitFreeze_fullProofPath() public {
        // Load the proof fixture generated by scripts/generate-fixture.ts
        string memory json = vm.readFile("test/fixtures/proof.json");

        // Parse proof fields
        bytes memory rlpBlockHeader = vm.parseJsonBytes(json, ".proof.rlpBlockHeader");
        bytes memory rlpReceipt = vm.parseJsonBytes(json, ".proof.rlpReceipt");
        bytes[] memory proofNodes = vm.parseJsonBytesArray(json, ".proof.proofNodes");
        bytes memory rlpTxIndex = vm.parseJsonBytes(json, ".proof.rlpTxIndex");
        uint256 logIndex = vm.parseJsonUint(json, ".proof.logIndex");

        // Pre-seed the l1BlockHashes mapping so _verifyProof can find the block hash.
        // l1BlockHashes is at storage slot 3 (freezes=0, recorded=1, knownTokens=2, l1BlockHashes=3)
        bytes32 slot = keccak256(abi.encode(FREEZE_BLOCK, uint256(3)));
        vm.store(address(registry), slot, FREEZE_BLOCK_HASH);

        // Sanity check: verify the block hash was stored
        assertEq(registry.l1BlockHashes(FREEZE_BLOCK), FREEZE_BLOCK_HASH);

        // ABI-encode the FreezeProof struct
        bytes memory proofData = abi.encode(
            FreezeRegistry.FreezeProof({
                rlpBlockHeader: rlpBlockHeader,
                rlpReceipt: rlpReceipt,
                proofNodes: proofNodes,
                rlpTxIndex: rlpTxIndex,
                logIndex: logIndex
            })
        );

        // Submit the freeze — this exercises the full proof verification path:
        // 1. Block header hash check against cached L1 hash
        // 2. Receipts root extraction from RLP-encoded block header
        // 3. MPT proof verification against receipts root
        // 4. Freeze log validation (event signature, token address, frozen address)
        vm.prank(alice);
        registry.submitFreeze(
            SOURCE_CHAIN, USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH, proofData
        );

        // Verify the freeze was recorded
        assertEq(registry.totalFreezes(), 1);
        (
            uint64 chain,
            address token,
            address frozen,
            uint256 amount,
            uint256 blockNum,
            uint256 ts,
            bytes32 txHash,
            address submitter
        ) = registry.freezes(0);

        assertEq(chain, SOURCE_CHAIN);
        assertEq(token, USDC);
        assertEq(frozen, FROZEN_ADDR);
        assertEq(amount, FREEZE_AMOUNT);
        assertEq(blockNum, FREEZE_BLOCK);
        assertEq(ts, FREEZE_TIMESTAMP);
        assertEq(txHash, FREEZE_TX_HASH);
        assertEq(submitter, alice); // Anyone can submit
    }

    function test_submitFreeze_revertBlockHashNotCached() public {
        string memory json = vm.readFile("test/fixtures/proof.json");

        bytes memory proofData = abi.encode(
            FreezeRegistry.FreezeProof({
                rlpBlockHeader: vm.parseJsonBytes(json, ".proof.rlpBlockHeader"),
                rlpReceipt: vm.parseJsonBytes(json, ".proof.rlpReceipt"),
                proofNodes: vm.parseJsonBytesArray(json, ".proof.proofNodes"),
                rlpTxIndex: vm.parseJsonBytes(json, ".proof.rlpTxIndex"),
                logIndex: vm.parseJsonUint(json, ".proof.logIndex")
            })
        );

        // Don't seed the block hash — should revert
        vm.expectRevert(FreezeRegistry.BlockHashNotAvailable.selector);
        registry.submitFreeze(
            SOURCE_CHAIN, USDC, FROZEN_ADDR, FREEZE_AMOUNT, FREEZE_BLOCK, FREEZE_TIMESTAMP, FREEZE_TX_HASH, proofData
        );
    }

    function test_submitFreeze_revertWrongFrozenAddress() public {
        string memory json = vm.readFile("test/fixtures/proof.json");

        bytes memory proofData = abi.encode(
            FreezeRegistry.FreezeProof({
                rlpBlockHeader: vm.parseJsonBytes(json, ".proof.rlpBlockHeader"),
                rlpReceipt: vm.parseJsonBytes(json, ".proof.rlpReceipt"),
                proofNodes: vm.parseJsonBytesArray(json, ".proof.proofNodes"),
                rlpTxIndex: vm.parseJsonBytes(json, ".proof.rlpTxIndex"),
                logIndex: vm.parseJsonUint(json, ".proof.logIndex")
            })
        );

        // Seed the correct block hash
        bytes32 slot = keccak256(abi.encode(FREEZE_BLOCK, uint256(3)));
        vm.store(address(registry), slot, FREEZE_BLOCK_HASH);

        // Submit with wrong frozen address — proof verifies but log validation fails
        vm.expectRevert(FreezeRegistry.FrozenAddressMismatch.selector);
        registry.submitFreeze(
            SOURCE_CHAIN,
            USDC,
            address(0xdead),
            FREEZE_AMOUNT,
            FREEZE_BLOCK,
            FREEZE_TIMESTAMP,
            FREEZE_TX_HASH,
            proofData
        );
    }

    // ──────────────────────────────────────────────
    //  Helpers
    // ──────────────────────────────────────────────

    uint256 private _entryCounter;

    function _makeEntry(address token, address frozen, uint256 amount, uint256 blockNum, uint256 ts, bytes32 txHash)
        internal
        pure
        returns (FreezeRegistry.BackfillEntry memory)
    {
        return FreezeRegistry.BackfillEntry({
            sourceChain: SOURCE_CHAIN,
            token: token,
            frozenAddress: frozen,
            amount: amount,
            blockNumber: blockNum,
            timestamp: ts,
            txHash: txHash
        });
    }

    function _makeBatch(uint256 size) internal returns (FreezeRegistry.BackfillEntry[] memory entries) {
        entries = new FreezeRegistry.BackfillEntry[](size);
        for (uint256 i = 0; i < size; i++) {
            _entryCounter++;
            entries[i] = _makeEntry(
                USDC,
                address(uint160(_entryCounter)),
                _entryCounter * 1e6,
                _entryCounter,
                1000000 + _entryCounter,
                keccak256(abi.encodePacked("tx", _entryCounter))
            );
        }
    }

    function _backfillN(uint256 n) internal {
        FreezeRegistry.BackfillEntry[] memory entries = _makeBatch(n);
        registry.batchSubmitHistorical(entries);
    }
}
