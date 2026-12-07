'use client';

import React, { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import {
  BookOpen,
  CheckCircle2,
  Cpu,
  Globe,
  Lock,
  Play,
  RotateCcw,
  Terminal,
  X,
} from 'lucide-react';
import { Incident, UserRole } from '@/types/aegisops';

interface IncidentDrawerProps {
  incident: Incident | null;
  onClose: () => void;
  onApproveHeal: (incidentId: string) => void;
  role: UserRole;
}

export function IncidentDrawer({ incident, onClose, onApproveHeal, role }: IncidentDrawerProps) {
  const [healing, setHealing] = useState(false);
  const canApprove = role === 'Admin' || role === 'DevOps Engineer';

  const handleHealClick = () => {
    if (!incident || !canApprove || incident.status === 'RESOLVED') return;
    setHealing(true);
    setTimeout(() => {
      onApproveHeal(incident.id);
      setHealing(false);
    }, 950);
  };

  return (
    <AnimatePresence>
      {incident && (
        <div className="fixed inset-0 z-50 flex justify-end">
          {/* Backdrop */}
          <motion.div
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            exit={{ opacity: 0 }}
            onClick={onClose}
            className="fixed inset-0 bg-black/70 backdrop-blur-sm"
          />

          {/* Slide-over Panel */}
          <motion.aside
            initial={{ x: '100%' }}
            animate={{ x: 0 }}
            exit={{ x: '100%' }}
            transition={{ type: 'spring', stiffness: 320, damping: 32 }}
            className="relative z-10 w-full max-w-2xl h-full overflow-y-auto border-l border-slate-800 bg-[#070c1c] p-6 shadow-2xl"
          >
            {/* Header */}
            <div className="flex items-start justify-between gap-4 border-b border-slate-800 pb-4">
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="font-mono text-xs font-bold text-cyan-300">{incident.id}</span>
                  <span className="rounded-md bg-slate-800 px-2 py-0.5 font-mono text-[11px] text-slate-300">
                    {incident.serviceName}
                  </span>
                  <span className="rounded-md bg-violet-500/15 border border-violet-500/30 px-2 py-0.5 font-mono text-[10px] text-violet-300">
                    {incident.n8nExecutionId}
                  </span>
                </div>
                <h2 className="mt-2 text-lg font-bold text-white">{incident.title}</h2>
                <p className="mt-1 font-mono text-xs text-rose-300/90">{incident.errorMessage}</p>
              </div>
              <button
                onClick={onClose}
                className="rounded-lg border border-slate-800 bg-slate-900 p-2 text-slate-400 hover:text-white cursor-pointer"
              >
                <X className="h-4 w-4" />
              </button>
            </div>

            <div className="mt-5 space-y-5">
              {/* AI Root Cause & Suggested Fix */}
              <div className="rounded-2xl border border-cyan-500/30 bg-gradient-to-br from-cyan-500/10 to-indigo-500/5 p-4">
                <div className="text-xs font-semibold uppercase tracking-wider text-cyan-300 mb-1.5">
                  AI Triage Root Cause Synthesis
                </div>
                <p className="text-xs leading-relaxed text-slate-200">{incident.aiRootCause}</p>
                <div className="mt-3 rounded-xl border border-slate-800 bg-slate-950/70 p-3">
                  <div className="text-[11px] font-semibold text-emerald-300 mb-1">
                    Recommended Self-Heal Action:
                  </div>
                  <p className="text-xs text-slate-300">{incident.suggestedFix}</p>
                </div>
              </div>

              {/* OpenClaw Browser Verification Snapshot */}
              <div className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
                <div className="flex items-center justify-between mb-3">
                  <div className="flex items-center gap-2 text-xs font-semibold text-white">
                    <Globe className="h-4 w-4 text-violet-400" />
                    <span>OpenClaw Autonomous UI Verification</span>
                  </div>
                  <span
                    className={`rounded-full px-2.5 py-0.5 text-[10px] font-semibold border ${
                      incident.openClawReport.checkPassed
                        ? 'bg-emerald-500/15 text-emerald-300 border-emerald-500/35'
                        : 'bg-rose-500/15 text-rose-300 border-rose-500/35'
                    }`}
                  >
                    HTTP {incident.openClawReport.httpStatus} ·{' '}
                    {incident.openClawReport.checkPassed ? 'PASSED' : 'FAILED'}
                  </span>
                </div>

                {/* Synthetic Browser Mock Frame */}
                <div className="rounded-xl border border-slate-800 bg-[#040711] overflow-hidden">
                  <div className="flex items-center justify-between px-3 py-2 bg-slate-900/90 border-b border-slate-800 text-[10px] font-mono text-slate-400">
                    <div className="flex items-center gap-1.5">
                      <span className="h-2 w-2 rounded-full bg-rose-500/80" />
                      <span className="h-2 w-2 rounded-full bg-amber-400/80" />
                      <span className="h-2 w-2 rounded-full bg-emerald-400/80" />
                      <span className="ml-2 text-slate-300">{incident.openClawReport.targetUrl}</span>
                    </div>
                    <span>{incident.openClawReport.capturedAt}</span>
                  </div>
                  <div className="p-3.5 space-y-2 text-xs">
                    <div className="text-slate-300">
                      <span className="text-slate-500">Flow Tested:</span> {incident.openClawReport.flowTested}
                    </div>
                    <div className="text-slate-300">
                      <span className="text-slate-500">DOM Probe:</span> {incident.openClawReport.domSummary}
                    </div>
                    {incident.openClawReport.consoleErrors.length > 0 && (
                      <div className="rounded-lg bg-rose-950/40 border border-rose-500/30 p-2.5 font-mono text-[11px] text-rose-300 space-y-1">
                        {incident.openClawReport.consoleErrors.map((err, i) => (
                          <div key={i}>&gt; {err}</div>
                        ))}
                      </div>
                    )}
                  </div>
                </div>
              </div>

              {/* Custom MCP Server Tool Execution Trace */}
              <div className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
                <div className="flex items-center gap-2 text-xs font-semibold text-white mb-3">
                  <Cpu className="h-4 w-4 text-cyan-400" />
                  <span>Custom MCP Server Tool Trace</span>
                </div>
                <div className="space-y-2.5">
                  {incident.mcpTraces.map((trace, idx) => (
                    <div
                      key={`${trace.toolName}-${idx}`}
                      className="rounded-xl border border-slate-800/90 bg-slate-950/70 p-3"
                    >
                      <div className="flex items-center justify-between gap-2 text-[11px]">
                        <span className="inline-flex items-center gap-1.5 font-mono font-semibold text-cyan-300">
                          <Terminal className="h-3 w-3" />
                          {trace.toolName}()
                        </span>
                        <div className="flex items-center gap-2">
                          <span className="font-mono text-[10px] text-slate-500">{trace.durationMs}ms</span>
                          <span
                            className={`rounded px-1.5 py-0.5 text-[10px] font-semibold ${
                              trace.status === 'BLOCKED_PENDING_APPROVAL'
                                ? 'bg-amber-500/20 text-amber-300'
                                : 'bg-emerald-500/20 text-emerald-300'
                            }`}
                          >
                            {trace.status}
                          </span>
                        </div>
                      </div>
                      <p className="mt-1.5 font-mono text-[11px] text-slate-300 leading-relaxed">
                        {trace.outputPreview}
                      </p>
                    </div>
                  ))}
                </div>
              </div>

              {/* RAG pgvector Citations */}
              <div className="rounded-2xl border border-slate-800 bg-slate-900/60 p-4">
                <div className="flex items-center gap-2 text-xs font-semibold text-white mb-3">
                  <BookOpen className="h-4 w-4 text-emerald-400" />
                  <span>RAG (pgvector) Runbook Citations</span>
                </div>
                <div className="space-y-2.5">
                  {incident.ragCitations.map((cit) => (
                    <div
                      key={cit.id}
                      className="rounded-xl border border-slate-800 bg-slate-950/70 p-3 space-y-2"
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="text-xs font-semibold text-white">{cit.title}</span>
                        <span className="rounded-full bg-emerald-500/15 border border-emerald-500/30 px-2 py-0.5 font-mono text-[10px] text-emerald-300">
                          {cit.similarity}% match
                        </span>
                      </div>
                      <p className="text-[11px] text-slate-400 leading-relaxed">{cit.excerpt}</p>
                      <div className="rounded-lg bg-slate-900 border border-slate-800 px-2.5 py-1.5 font-mono text-[11px] text-cyan-300 overflow-x-auto">
                        $ {cit.recommendedCommand}
                      </div>
                    </div>
                  ))}
                </div>
              </div>

              {/* Human-in-the-Loop 1-Tap Self-Heal Action Footer */}
              <div className="sticky bottom-0 pt-3 pb-1 bg-[#070c1c]/95 backdrop-blur-md border-t border-slate-800">
                {incident.status === 'RESOLVED' ? (
                  <div className="flex items-center justify-center gap-2 rounded-xl border border-emerald-500/40 bg-emerald-500/15 py-3 text-xs font-semibold text-emerald-300">
                    <CheckCircle2 className="h-4 w-4" />
                    <span>
                      Incident Resolved via Self-Heal ({incident.mttrMinutes ?? 2.1} mins MTTR)
                    </span>
                  </div>
                ) : (
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                    <div className="text-[11px] text-slate-400">
                      {canApprove ? (
                        <span>
                          Signed in as <strong className="text-cyan-300">{role}</strong> — Authorized for MCP container restart.
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1.5 text-amber-300">
                          <Lock className="h-3.5 w-3.5" />
                          Viewer role cannot execute self-heal. Switch role in sidebar.
                        </span>
                      )}
                    </div>
                    <button
                      onClick={handleHealClick}
                      disabled={!canApprove || healing}
                      className={`inline-flex items-center justify-center gap-2 rounded-xl px-5 py-2.5 text-xs font-semibold transition-all cursor-pointer ${
                        !canApprove
                          ? 'bg-slate-800 text-slate-500 border border-slate-700 cursor-not-allowed'
                          : 'bg-gradient-to-r from-emerald-500 to-cyan-500 text-slate-950 font-bold shadow-lg shadow-emerald-500/25 hover:brightness-110'
                      }`}
                    >
                      {healing ? (
                        <>
                          <RotateCcw className="h-4 w-4 animate-spin" />
                          <span>Restarting Container...</span>
                        </>
                      ) : (
                        <>
                          <Play className="h-4 w-4" />
                          <span>1-Tap Approve Self-Heal</span>
                        </>
                      )}
                    </button>
                  </div>
                )}
              </div>
            </div>
          </motion.aside>
        </div>
      )}
    </AnimatePresence>
  );
}
