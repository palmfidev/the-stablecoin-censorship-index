export const TOKEN_LABELS: Record<string, string> = {
  "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48": "USDC",
  "0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48": "USDC",
  "0xdAC17F958D2ee523a2206206994597C13D831ec7": "USDT",
  "0xdac17f958d2ee523a2206206994597c13d831ec7": "USDT",
};

export const CHAIN_LABELS: Record<number, string> = {
  1: "Ethereum",
};

export const ETHERSCAN_TX_URL = "https://etherscan.io/tx/";
export const ETHERSCAN_ADDRESS_URL = "https://etherscan.io/address/";

export const PAGE_SIZE = 25;

// All tracked tokens for the breakdown view.
// Tokens in TOKEN_LABELS are tracked on-chain; others (like Palm USD) are
// included editorially to highlight their zero-freeze record.
export interface TokenInfo {
  symbol: string;
  issuer: string;
  color: "blue" | "emerald" | "amber";
}

export const ALL_TOKENS: TokenInfo[] = [
  { symbol: "USDC", issuer: "Circle", color: "blue" },
  { symbol: "USDT", issuer: "Tether", color: "emerald" },
  { symbol: "PUSD", issuer: "Palm", color: "amber" },
];
