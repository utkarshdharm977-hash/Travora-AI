'use client';

import React from 'react';
import { motion } from 'framer-motion';
import { BarChart3, Clock, ShieldCheck, TrendingDown } from 'lucide-react';
import { Incident } from '@/types/aegisops';

interface AnalyticsViewProps {
  incidents: Incident[];
}

const WEEKLY_MTTR = [
  { day: 'Mon', manual: 34, aegis: 6.2 },
  { day: 'Tue', manual: 28, aegis: 5.1 },
  { day: 'Wed', manual: 42, aegis: 4.8 },
  { day: 'Thu', manual: 31, aegis: 4.0 },
  { day: 'Fri', manual: 39, aegis: 3.6 },
  { day: 'Sat', manual: 25, aegis: 3.2 },
  { day: 'Sun', manual: 29, aegis: 2.9 },
];

export function AnalyticsView({ incidents }: AnalyticsViewProps) {
  const resolvedCount = incidents.filter((i) => i.status === 'RESOLVED').length;
  const criticalCount = incidents.filter((i) => i.severity === 'CRITICAL').length;
  const highCount = incidents.filter((i) => i.severity === 'HIGH').length;
  const otherCount = Math.max(0, incidents.length - criticalCount - highCount);

  return (
    <div className="space-y-6">
      <div className="glass-panel rounded-2xl p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold text-white flex items-center gap-2">
            <BarChart3 className="h-5 w-5 text-cyan-400" />
            MTTR &amp; Reliability Analytics
          </h2>
          <p className="text-xs text-slate-400 mt-1">
            Comparing Manual SRE Triage vs. AegisOps Autonomous Triage (n8n + RAG + MCP + OpenClaw).
          </p>
        </div>
        <div className="inline-flex items-center gap-2 rounded-xl border border-emerald-500/35 bg-emerald-500/10 px-3.5 py-2 text-xs font-semibold text-emerald-300">
          <TrendingDown className="h-4 w-4" />
          <span>MTTR Reduced by 82%</span>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5">
        {/* Bar Comparison Chart */}
        <div className="lg:col-span-8 glass-panel rounded-2xl p-5">
          <div className="flex items-center justify-between mb-6">
            <h3 className="text-sm font-bold text-white flex items-center gap-2">
              <Clock className="h-4 w-4 text-cyan-400" />
              7-Day MTTR Comparison (Minutes)
            </h3>
            <div className="flex items-center gap-4 text-[11px]">
              <span className="flex items-center gap-1.5 text-slate-400">
                <span className="h-2.5 w-2.5 rounded-sm bg-slate-600" /> Manual Triage
              </span>
              <span className="flex items-center gap-1.5 text-cyan-300">
                <span className="h-2.5 w-2.5 rounded-sm bg-gradient-to-t from-cyan-500 to-indigo-400" /> AegisOps Copilot
              </span>
            </div>
          </div>

          <div className="grid grid-cols-7 gap-3 items-end h-56 pt-4">
            {WEEKLY_MTTR.map((item, idx) => {
              const manualH = Math.round((item.manual / 45) * 100);
              const aegisH = Math.max(10, Math.round((item.aegis / 45) * 100));
              return (
                <div key={item.day} className="flex flex-col items-center h-full justify-end gap-2">
                  <div className="flex items-end gap-1.5 w-full justify-center h-44">
                    <motion.div
                      initial={{ height: 0 }}
                      animate={{ height: `${manualH}%` }}
                      transition={{ duration: 0.6, delay: idx * 0.05 }}
                      className="w-3.5 sm:w-5 rounded-t-md bg-slate-700/80 border border-slate-600/40"
                      title={`Manual: ${item.manual}m`}
                    />
                    <motion.div
                      initial={{ height: 0 }}
                      animate={{ height: `${aegisH}%` }}
                      transition={{ duration: 0.6, delay: idx * 0.05 + 0.1 }}
                      className="w-3.5 sm:w-5 rounded-t-md bg-gradient-to-t from-cyan-500 to-indigo-500 shadow-lg shadow-cyan-500/20"
                      title={`AegisOps: ${item.aegis}m`}
                    />
                  </div>
                  <div className="text-center">
                    <div className="text-[11px] font-semibold text-slate-300">{item.day}</div>
                    <div className="font-mono text-[10px] text-cyan-400">{item.aegis}m</div>
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        {/* Severity & Resolution Summary */}
        <div className="lg:col-span-4 glass-panel rounded-2xl p-5 flex flex-col justify-between">
          <div>
            <h3 className="text-sm font-bold text-white flex items-center gap-2 mb-4">
              <ShieldCheck className="h-4 w-4 text-emerald-400" />
              Live Session Summary
            </h3>

            <div className="space-y-3.5">
              {[
                { label: 'Critical Incidents', count: criticalCount, total: incidents.length, bar: 'bg-rose-500' },
                { label: 'High Severity', count: highCount, total: incidents.length, bar: 'bg-amber-400' },
                { label: 'Medium / Low', count: otherCount, total: incidents.length, bar: 'bg-cyan-400' },
                { label: 'Resolved via Self-Heal', count: resolvedCount, total: incidents.length, bar: 'bg-emerald-400' },
              ].map((row) => {
                const pct = row.total > 0 ? Math.round((row.count / row.total) * 100) : 0;
                return (
                  <div key={row.label} className="space-y-1">
                    <div className="flex justify-between text-xs">
                      <span className="text-slate-300">{row.label}</span>
                      <span className="font-mono text-slate-200">
                        {row.count} ({pct}%)
                      </span>
                    </div>
                    <div className="h-2 rounded-full bg-slate-800 overflow-hidden">
                      <motion.div
                        initial={{ width: 0 }}
                        animate={{ width: `${pct}%` }}
                        transition={{ duration: 0.6 }}
                        className={`h-full rounded-full ${row.bar}`}
                      />
                    </div>
                  </div>
                );
              })}
            </div>
          </div>

          <div className="mt-6 rounded-xl border border-slate-800 bg-slate-900/70 p-3.5 text-xs text-slate-300">
            <div className="font-semibold text-white mb-1">Android On-Call Sync</div>
            <p className="text-[11px] text-slate-400 leading-relaxed">
              Every incident resolved from Web or Android updates the shared MTTR audit trail and RAG postmortem store.
            </p>
          </div>
        </div>
      </div>
    </div>
  );
}
