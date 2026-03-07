import { createPublicClient, http } from "viem";
import { base } from "viem/chains";

// TODO: Replace with deployed contract address
export const FREEZE_REGISTRY_ADDRESS =
  "0x0000000000000000000000000000000000000000" as const;

export const publicClient = createPublicClient({
  chain: base,
  transport: http(),
});
