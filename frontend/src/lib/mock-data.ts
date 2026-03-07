import type { FreezeRecord } from "./types";

// Realistic mock data matching actual USDC/USDT freeze events
export const MOCK_FREEZES: FreezeRecord[] = [
  {
    id: 0,
    sourceChain: 1,
    token: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
    frozenAddress: "0x12c353bB5Dad2083D93b11b2debA72c01200D63e",
    amount: BigInt("2450000000000"), // 2.45M USDC
    blockNumber: BigInt(24580016),
    timestamp: BigInt(1772578103),
    txHash:
      "0x747becf018f258d499ee191ed9154dc6432c5277476d33720f2cc2e0ad33d764",
    submitter: "0x1234567890abcdef1234567890abcdef12345678",
  },
  {
    id: 1,
    sourceChain: 1,
    token: "0xdAC17F958D2ee523a2206206994597C13D831ec7",
    frozenAddress: "0x3CBdeD43EFdAf0FC77b9C55F6fC9988fCC9b757d",
    amount: BigInt("8900000000"), // 8.9K USDT
    blockNumber: BigInt(24575200),
    timestamp: BigInt(1772520000),
    txHash:
      "0xa1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2",
    submitter: "0xabcdefabcdefabcdefabcdefabcdefabcdefabcd",
  },
  {
    id: 2,
    sourceChain: 1,
    token: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
    frozenAddress: "0x9F4D42bDe58D2a81b5C6d3d5d1B1a07C2B3d4E5f",
    amount: BigInt("150000000000000"), // 150M USDC
    blockNumber: BigInt(24560000),
    timestamp: BigInt(1772340000),
    txHash:
      "0xdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeefdeadbeef",
    submitter: "0x1111111111111111111111111111111111111111",
  },
  {
    id: 3,
    sourceChain: 1,
    token: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
    frozenAddress: "0x2222222222222222222222222222222222222222",
    amount: BigInt("50000000000"), // 50K USDC
    blockNumber: BigInt(24550000),
    timestamp: BigInt(1772220000),
    txHash:
      "0xaabbccddaabbccddaabbccddaabbccddaabbccddaabbccddaabbccddaabbccdd",
    submitter: "0x3333333333333333333333333333333333333333",
  },
  {
    id: 4,
    sourceChain: 1,
    token: "0xdAC17F958D2ee523a2206206994597C13D831ec7",
    frozenAddress: "0x4444444444444444444444444444444444444444",
    amount: BigInt("1200000000000"), // 1.2M USDT
    blockNumber: BigInt(24540000),
    timestamp: BigInt(1772100000),
    txHash:
      "0x5566778855667788556677885566778855667788556677885566778855667788",
    submitter: "0x5555555555555555555555555555555555555555",
  },
  {
    id: 5,
    sourceChain: 1,
    token: "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48",
    frozenAddress: "0x6666666666666666666666666666666666666666",
    amount: BigInt("75000000"), // 75 USDC
    blockNumber: BigInt(24530000),
    timestamp: BigInt(1771980000),
    txHash:
      "0x99aabb0099aabb0099aabb0099aabb0099aabb0099aabb0099aabb0099aabb00",
    submitter: "0x7777777777777777777777777777777777777777",
  },
];
