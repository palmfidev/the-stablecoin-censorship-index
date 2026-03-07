export interface FreezeRecord {
  id: number;
  sourceChain: number;
  token: string;
  frozenAddress: string;
  amount: bigint;
  blockNumber: bigint;
  timestamp: bigint;
  txHash: string;
  submitter: string;
}
