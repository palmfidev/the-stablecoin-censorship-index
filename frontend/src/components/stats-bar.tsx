"use client";

import type { FreezeRecord } from "@/lib/types";
import { formatToken } from "@/lib/format";

interface StatsBarProps {
  freezes: FreezeRecord[];
}

export function StatsBar({ freezes }: StatsBarProps) {
  const totalFreezes = freezes.length;

  const usdcCount = freezes.filter(
    (f) => formatToken(f.token) === "USDC"
  ).length;
  const usdtCount = freezes.filter(
    (f) => formatToken(f.token) === "USDT"
  ).length;

  const uniqueAddresses = new Set(
    freezes.map((f) => f.frozenAddress.toLowerCase())
  ).size;

  const totalValueUSDC = freezes
    .filter((f) => formatToken(f.token) === "USDC")
    .reduce((sum, f) => sum + f.amount, BigInt(0));
  const totalValueUSDT = freezes
    .filter((f) => formatToken(f.token) === "USDT")
    .reduce((sum, f) => sum + f.amount, BigInt(0));

  // Both USDC and USDT have 6 decimals, so we can add them directly
  const totalUSD = Number(totalValueUSDC + totalValueUSDT) / 1e6;

  const formatUSD = (value: number) => {
    if (value >= 1e9) return `$${(value / 1e9).toFixed(1)}B`;
    if (value >= 1e6) return `$${(value / 1e6).toFixed(1)}M`;
    if (value >= 1e3) return `$${(value / 1e3).toFixed(0)}K`;
    return `$${value.toFixed(0)}`;
  };

  return (
    <div className="grid grid-cols-3 gap-4 mb-8">
      <StatCard label="Total Freezes" value={totalFreezes.toString()} />
      <StatCard label="Total Value Frozen" value={formatUSD(totalUSD)} accent />
      <StatCard
        label="Unique Addresses"
        value={uniqueAddresses.toString()}
      />
    </div>
  );
}

function StatCard({
  label,
  value,
  accent,
}: {
  label: string;
  value: string;
  accent?: boolean;
}) {
  return (
    <div className="border border-zinc-800 bg-zinc-900/50 px-4 py-4 rounded-none">
      <div className="text-[11px] uppercase tracking-[0.15em] text-zinc-500 mb-1">
        {label}
      </div>
      <div
        className={`text-xl font-semibold font-mono ${
          accent ? "text-red-400" : "text-zinc-100"
        }`}
      >
        {value}
      </div>
    </div>
  );
}
