'use client';

import React from 'react';
import { motion } from 'framer-motion';
import { Flame, Radio, Search, Smartphone, Sparkles } from 'lucide-react';
import { UserRole } from '@/types/aegisops';

interface TopTelemetryBarProps {
  searchQuery: string;
  onSearchChange: (val: string) => void;
  onSimulateCrash: () => void;
  isSimulating: boolean;
  role: UserRole;
  openCount: number;
}

export function TopTelemetryBar({
  searchQuery,
  onSearchChange,
  onSimulateCrash,
  isSimulating,
  role,
  openCount,
}: TopTelemetryBarProps) {
  const canTriggerFault = role !== 'Viewer';

  return (
    <header className="sticky top-0 z-30 border-b border-slate-800/80 bg-[#050814]/80 backdrop-blur-xl px-4 sm:px-6 lg:px-8 py-3.5">
      <div className="flex flex-col md:flex-row md:items-center md:justify-between gap-3">
        {/* Left: Status + Search */}
        <div className="flex flex-col sm:flex-row sm:items-center gap-3 flex-1">
          <div className="inline-flex items-center gap-2 rounded-full border border-slate-700/80 bg-slate-900/75 px-3 py-1.5 text-xs">
            <Radio
              className={`h-3.5 w-3.5 ${
                openCount > 0 ? 'text-rose-400 animate-pulse' : 'text-emerald-400'
              }`}
            />
            <span className="text-slate-300 font-medium">
              {openCount > 0 ? `${openCount} Active Incident${openCount > 1 ? 's' : ''}` : 'All Mesh Services Healthy'}
            </span>
          </div>

          <div className="relative flex-1 max-w-md">
            <Search className="absolute left-3 top-1/2 -translate-y-1/2 h-4 w-4 text-slate-400" />
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => onSearchChange(e.target.value)}
              placeholder="Search services, INC-IDs, error logs, runbooks..."
              className="w-full rounded-xl border border-slate-800 bg-slate-900/70 pl-9 pr-4 py-2 text-xs text-slate-100 placeholder:text-slate-500 focus:outline-none focus:border-cyan-500/60 focus:ring-1 focus:ring-cyan-500/30"
            />
          </div>
        </div>

        {/* Right: Android Sync Pill + Simulate Crash CTA */}
        <div className="flex items-center gap-2.5">
          <div className="hidden xl:flex items-center gap-1.5 rounded-xl border border-emerald-500/25 bg-emerald-500/10 px-3 py-2 text-[11px] text-emerald-300">
            <Smartphone className="h-3.5 w-3.5" />
            <span>On-Call Android Sync: Ready</span>
          </div>

          <motion.button
            whileHover={canTriggerFault && !isSimulating ? { scale: 1.02 } : undefined}
            whileTap={canTriggerFault && !isSimulating ? { scale: 0.98 } : undefined}
            onClick={onSimulateCrash}
            disabled={!canTriggerFault || isSimulating}
            className={`inline-flex items-center gap-2 rounded-xl px-4 py-2 text-xs font-semibold transition-all shadow-lg cursor-pointer ${
              !canTriggerFault
                ? 'bg-slate-800 text-slate-500 border border-slate-700 cursor-not-allowed'
                : isSimulating
                ? 'bg-amber-500/20 text-amber-200 border border-amber-500/40'
                : 'bg-gradient-to-r from-rose-500 via-orange-500 to-amber-500 text-white shadow-rose-500/25 hover:brightness-110'
            }`}
            title={
              !canTriggerFault
                ? 'Switch RBAC role to Admin or DevOps Engineer to simulate faults'
                : 'Trigger live n8n -> OpenClaw -> RAG + MCP pipeline simulation'
            }
          >
            {isSimulating ? (
              <>
                <Sparkles className="h-3.5 w-3.5 animate-spin" />
                <span>Running n8n + MCP Triage...</span>
              </>
            ) : (
              <>
                <Flame className="h-3.5 w-3.5" />
                <span>Simulate Service Crash</span>
              </>
            )}
          </motion.button>
        </div>
      </div>
    </header>
  );
}
