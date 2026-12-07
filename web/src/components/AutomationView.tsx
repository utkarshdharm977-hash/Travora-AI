'use client';

import React from 'react';
import { motion } from 'framer-motion';
import { ArrowRight, Bell, CheckCircle2, Globe, Lock, Webhook, Workflow } from 'lucide-react';
import { AutomationRule, UserRole } from '@/types/aegisops';

interface AutomationViewProps {
  rules: AutomationRule[];
  onToggleRule: (id: string) => void;
  role: UserRole;
}

const N8N_NODES = [
  { title: 'Webhook Trigger', sub: 'POST /aegisops-incident', color: 'border-cyan-500/40 text-cyan-300' },
  { title: 'Normalize & Classify', sub: 'JS Code Severity Tag', color: 'border-blue-500/40 text-blue-300' },
  { title: 'RAG + MCP Triage', sub: 'FastAPI /api/triage', color: 'border-violet-500/40 text-violet-300' },
  { title: 'OpenClaw Verify', sub: 'Staging UI + DOM Check', color: 'border-amber-500/40 text-amber-300' },
  { title: 'On-Call Dispatch', sub: 'Android + Discord + Issue', color: 'border-emerald-500/40 text-emerald-300' },
];

export function AutomationView({ rules, onToggleRule, role }: AutomationViewProps) {
  const isAdmin = role === 'Admin';

  return (
    <div className="space-y-6">
      {/* n8n Live Pipeline Flow Visualization */}
      <div className="glass-panel rounded-2xl p-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-5">
          <div>
            <h2 className="text-lg font-bold text-white flex items-center gap-2">
              <Workflow className="h-5 w-5 text-cyan-400" />
              n8n Event Orchestration &amp; OpenClaw Pipeline
            </h2>
            <p className="text-xs text-slate-400 mt-1">
              Visual mapping of <code className="text-cyan-300">n8n/aegisops-incident-workflow.json</code> running on port 5678.
            </p>
          </div>
          <span className="inline-flex items-center gap-1.5 rounded-full bg-emerald-500/15 border border-emerald-500/35 px-3 py-1 text-[11px] font-semibold text-emerald-300">
            <Webhook className="h-3.5 w-3.5" /> Workflow Active
          </span>
        </div>

        <div className="flex flex-col lg:flex-row items-stretch lg:items-center gap-2.5">
          {N8N_NODES.map((node, idx) => (
            <React.Fragment key={node.title}>
              <motion.div
                initial={{ opacity: 0, y: 8 }}
                animate={{ opacity: 1, y: 0 }}
                transition={{ delay: idx * 0.08 }}
                className={`flex-1 rounded-xl border bg-slate-900/75 p-3.5 ${node.color}`}
              >
                <div className="text-[10px] font-mono uppercase opacity-75">Node 0{idx + 1}</div>
                <div className="text-xs font-bold text-white mt-0.5">{node.title}</div>
                <div className="text-[11px] text-slate-400 mt-1 font-mono">{node.sub}</div>
              </motion.div>
              {idx < N8N_NODES.length - 1 && (
                <div className="hidden lg:flex items-center justify-center w-8 shrink-0">
                  <div className="h-1 w-full rounded-full flow-connector" />
                  <ArrowRight className="h-3.5 w-3.5 text-cyan-400 -ml-1 shrink-0" />
                </div>
              )}
            </React.Fragment>
          ))}
        </div>
      </div>

      {/* Automation Rules & OpenClaw Synthetic Checks */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5">
        <div className="lg:col-span-7 glass-panel rounded-2xl p-5">
          <div className="flex items-center justify-between mb-4">
            <h3 className="text-sm font-bold text-white flex items-center gap-2">
              <Bell className="h-4 w-4 text-amber-400" />
              Automation &amp; Alert Rules
            </h3>
            {!isAdmin && (
              <span className="inline-flex items-center gap-1 text-[11px] text-amber-300">
                <Lock className="h-3 w-3" /> Admin required to toggle
              </span>
            )}
          </div>

          <div className="space-y-3">
            {rules.map((rule) => (
              <div
                key={rule.id}
                className="rounded-xl border border-slate-800 bg-slate-900/60 p-3.5 flex items-center justify-between gap-4"
              >
                <div>
                  <div className="text-xs font-semibold text-white">{rule.name}</div>
                  <div className="mt-1 flex items-center gap-2 flex-wrap text-[11px] text-slate-400">
                    <span className="font-mono text-cyan-300">{rule.trigger}</span>
                    <span>→</span>
                    <span>{rule.channel}</span>
                    <span className="text-slate-500">({rule.executions24h} runs/24h)</span>
                  </div>
                </div>
                <button
                  onClick={() => onToggleRule(rule.id)}
                  disabled={!isAdmin}
                  className={`relative inline-flex h-6 w-11 shrink-0 items-center rounded-full transition-colors cursor-pointer ${
                    !isAdmin ? 'opacity-50 cursor-not-allowed' : ''
                  } ${rule.enabled ? 'bg-cyan-500' : 'bg-slate-700'}`}
                >
                  <span
                    className={`inline-block h-4 w-4 transform rounded-full bg-white transition-transform ${
                      rule.enabled ? 'translate-x-6' : 'translate-x-1'
                    }`}
                  />
                </button>
              </div>
            ))}
          </div>
        </div>

        {/* OpenClaw Synthetic Probes */}
        <div className="lg:col-span-5 glass-panel rounded-2xl p-5">
          <h3 className="text-sm font-bold text-white flex items-center gap-2 mb-4">
            <Globe className="h-4 w-4 text-violet-400" />
            OpenClaw Synthetic Monitors
          </h3>
          <div className="space-y-3">
            {[
              {
                flow: 'Staging Login & JWT Refresh',
                url: 'https://staging.aegisops.dev/auth/login',
                status: 'PASS (200 OK)',
                time: '410ms',
                ok: true,
              },
              {
                flow: 'Cart -> Checkout Confirm CTA',
                url: 'https://staging.aegisops.dev/checkout',
                status: 'FAIL (502 Bad Gateway)',
                time: '4820ms',
                ok: false,
              },
              {
                flow: 'RAG Search & Runbook Render',
                url: 'https://staging.aegisops.dev/runbooks',
                status: 'PASS (200 OK)',
                time: '295ms',
                ok: true,
              },
            ].map((probe) => (
              <div
                key={probe.flow}
                className="rounded-xl border border-slate-800 bg-slate-900/60 p-3.5 space-y-1.5"
              >
                <div className="flex items-center justify-between text-xs">
                  <span className="font-semibold text-white">{probe.flow}</span>
                  <span
                    className={`inline-flex items-center gap-1 font-mono text-[10px] font-semibold ${
                      probe.ok ? 'text-emerald-300' : 'text-rose-300'
                    }`}
                  >
                    {probe.ok && <CheckCircle2 className="h-3 w-3" />}
                    {probe.status}
                  </span>
                </div>
                <div className="flex items-center justify-between font-mono text-[10px] text-slate-400">
                  <span>{probe.url}</span>
                  <span>{probe.time}</span>
                </div>
              </div>
            ))}
          </div>
        </div>
      </div>
    </div>
  );
}
