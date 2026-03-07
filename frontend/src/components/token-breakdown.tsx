"use client";

import type { FreezeRecord } from "@/lib/types";
import { ALL_TOKENS } from "@/lib/constants";
import { formatToken } from "@/lib/format";

interface TokenBreakdownProps {
  freezes: FreezeRecord[];
}

const COLOR_MAP = {
  blue: {
    badge: "text-blue-300 border-blue-800/50 bg-blue-950/30",
    accent: "text-blue-400",
    bar: "bg-blue-500",
    glow: "shadow-blue-500/10",
  },
  emerald: {
    badge: "text-emerald-300 border-emerald-800/50 bg-emerald-950/30",
    accent: "text-emerald-400",
    bar: "bg-emerald-500",
    glow: "shadow-emerald-500/10",
  },
  amber: {
    badge: "text-amber-300 border-amber-800/50 bg-amber-950/30",
    accent: "text-amber-400",
    bar: "bg-amber-500",
    glow: "shadow-amber-500/10",
  },
} as const;

export function TokenBreakdown({ freezes }: TokenBreakdownProps) {
  const maxFreezes = Math.max(
    1,
    ...ALL_TOKENS.map(
      (t) => freezes.filter((f) => formatToken(f.token) === t.symbol).length
    )
  );

  return (
    <div className="mb-10">
      <h2 className="text-[11px] font-mono uppercase tracking-[0.2em] text-zinc-500 mb-4">
        By Token
      </h2>
      <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
        {ALL_TOKENS.map((token) => {
          const tokenFreezes = freezes.filter(
            (f) => formatToken(f.token) === token.symbol
          );
          const count = tokenFreezes.length;
          const totalValue =
            tokenFreezes.reduce((sum, f) => sum + f.amount, BigInt(0));
          const totalUSD = Number(totalValue) / 1e6;
          const uniqueAddresses = new Set(
            tokenFreezes.map((f) => f.frozenAddress.toLowerCase())
          ).size;
          const colors = COLOR_MAP[token.color];
          const barWidth = (count / maxFreezes) * 100;

          return (
            <div
              key={token.symbol}
              className={`border border-zinc-800 bg-zinc-900/50 p-5 relative overflow-hidden ${
                count === 0 ? "opacity-90" : ""
              }`}
            >
              {/* Token header */}
              <div className="flex items-center justify-between mb-4">
                <div className="flex items-center gap-3">
                  <span
                    className={`inline-flex items-center px-2.5 py-1 text-[11px] font-mono font-semibold tracking-wider border ${colors.badge}`}
                  >
                    {token.symbol}
                  </span>
                  <span className="text-[11px] text-zinc-600 font-mono">
                    {token.issuer}
                  </span>
                </div>
              </div>

              {/* Freeze count — the star number */}
              <div className="mb-3">
                <div
                  className={`text-3xl font-mono font-semibold ${
                    count === 0 ? "text-zinc-600" : "text-red-400"
                  }`}
                >
                  {count === 0 ? "0" : count.toLocaleString()}
                </div>
                <div className="text-[11px] uppercase tracking-[0.15em] text-zinc-600 mt-0.5">
                  {count === 1 ? "Freeze" : "Freezes"}
                </div>
              </div>

              {/* Bar — visual proportion */}
              <div className="h-1 bg-zinc-800 mb-4 rounded-full overflow-hidden">
                {count > 0 && (
                  <div
                    className={`h-full ${colors.bar} rounded-full transition-all duration-500`}
                    style={{ width: `${barWidth}%` }}
                  />
                )}
              </div>

              {/* Stats */}
              <div className="grid grid-cols-2 gap-x-4 gap-y-2">
                <div>
                  <div className="text-[10px] uppercase tracking-[0.15em] text-zinc-600">
                    Value Frozen
                  </div>
                  <div
                    className={`text-sm font-mono ${
                      count === 0 ? "text-zinc-600" : "text-zinc-300"
                    }`}
                  >
                    {count === 0 ? "$0" : formatUSD(totalUSD)}
                  </div>
                </div>
                <div>
                  <div className="text-[10px] uppercase tracking-[0.15em] text-zinc-600">
                    Addresses
                  </div>
                  <div
                    className={`text-sm font-mono ${
                      count === 0 ? "text-zinc-600" : "text-zinc-300"
                    }`}
                  >
                    {uniqueAddresses}
                  </div>
                </div>
              </div>

              {/* Zero state: subtle message */}
              {count === 0 && (
                <div className="mt-4 pt-3 border-t border-zinc-800/50">
                  <div className="text-[11px] text-zinc-600 italic">
                    No freezes recorded
                  </div>
                </div>
              )}
            </div>
          );
        })}
      </div>
    </div>
  );
}

function formatUSD(value: number) {
  if (value >= 1e9) return `$${(value / 1e9).toFixed(1)}B`;
  if (value >= 1e6) return `$${(value / 1e6).toFixed(1)}M`;
  if (value >= 1e3) return `$${(value / 1e3).toFixed(0)}K`;
  return `$${value.toFixed(0)}`;
}
