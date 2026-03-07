"use client";

import type { FreezeRecord } from "@/lib/types";
import {
  truncateAddress,
  truncateHash,
  formatToken,
  formatAmount,
  formatDate,
  formatDateTime,
} from "@/lib/format";
import { ETHERSCAN_TX_URL, ETHERSCAN_ADDRESS_URL } from "@/lib/constants";

interface FreezeTableProps {
  freezes: FreezeRecord[];
}

export function FreezeTable({ freezes }: FreezeTableProps) {
  if (freezes.length === 0) {
    return (
      <div className="border border-zinc-800 bg-zinc-900/30 p-12 text-center">
        <div className="text-zinc-500 text-sm">No freeze records found.</div>
      </div>
    );
  }

  return (
    <div className="border border-zinc-800 overflow-x-auto">
      <table className="w-full text-sm">
        <thead>
          <tr className="bg-zinc-900/80 border-b border-zinc-800">
            <th className="text-left px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              #
            </th>
            <th className="text-left px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              Frozen Address
            </th>
            <th className="text-left px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              Token
            </th>
            <th className="text-right px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              Amount Frozen
            </th>
            <th className="text-left px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              Block
            </th>
            <th className="text-left px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              Date
            </th>
            <th className="text-left px-4 py-3 text-[11px] uppercase tracking-[0.15em] text-zinc-500 font-medium">
              Tx
            </th>
          </tr>
        </thead>
        <tbody>
          {freezes.map((freeze, i) => (
            <FreezeRow key={freeze.id} freeze={freeze} even={i % 2 === 0} />
          ))}
        </tbody>
      </table>
    </div>
  );
}

function FreezeRow({
  freeze,
  even,
}: {
  freeze: FreezeRecord;
  even: boolean;
}) {
  const token = formatToken(freeze.token);
  const isUSDC = token === "USDC";

  return (
    <tr
      className={`border-b border-zinc-800/50 hover:bg-zinc-800/30 transition-colors ${
        even ? "bg-transparent" : "bg-zinc-900/20"
      }`}
    >
      <td className="px-4 py-3 font-mono text-zinc-600 text-xs">
        {freeze.id}
      </td>
      <td className="px-4 py-3">
        <a
          href={`${ETHERSCAN_ADDRESS_URL}${freeze.frozenAddress}`}
          target="_blank"
          rel="noopener noreferrer"
          className="font-mono text-zinc-300 hover:text-white transition-colors text-xs"
        >
          {truncateAddress(freeze.frozenAddress)}
        </a>
      </td>
      <td className="px-4 py-3">
        <span
          className={`inline-flex items-center px-2 py-0.5 text-[10px] font-mono font-semibold tracking-wider border ${
            isUSDC
              ? "text-blue-300 border-blue-800/50 bg-blue-950/30"
              : "text-emerald-300 border-emerald-800/50 bg-emerald-950/30"
          }`}
        >
          {token}
        </span>
      </td>
      <td className="px-4 py-3 text-right font-mono text-red-400/90 text-xs">
        {formatAmount(freeze.amount, freeze.token)}
      </td>
      <td className="px-4 py-3 font-mono text-zinc-500 text-xs">
        {freeze.blockNumber.toLocaleString()}
      </td>
      <td className="px-4 py-3 text-zinc-400 text-xs" title={formatDateTime(freeze.timestamp)}>
        {formatDate(freeze.timestamp)}
      </td>
      <td className="px-4 py-3">
        <a
          href={`${ETHERSCAN_TX_URL}${freeze.txHash}`}
          target="_blank"
          rel="noopener noreferrer"
          className="font-mono text-zinc-500 hover:text-zinc-300 transition-colors text-xs"
        >
          {truncateHash(freeze.txHash)}
        </a>
      </td>
    </tr>
  );
}
