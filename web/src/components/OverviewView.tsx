'use client';

import React, { useState } from 'react';
import { motion } from 'framer-motion';
import {
  AlertTriangle,
  ArrowUpRight,
  CheckCircle2,
  Clock,
  Cpu,
  Database,
  Server,
  ShieldAlert,
  Sparkles,
  Zap,
} from 'lucide-react';
import { Incident, ServiceItem, Severity, UserRole } from '@/types/aegisops';

interface OverviewViewProps {
  services: ServiceItem[];
  incidents: Incident[];
  onSelectIncident: (incident: Incident) => void;
  onInjectServiceFault: (service: ServiceItem) => void;
  simulationStep: number;
  isSimulating: boolean;
  role: UserRole;
  searchQuery: string;
}

const PIPELINE_STEPS = [
  { id: 1, label: 'Target Microservice 502', sub: 'Error Detected' },
  { id: 2, label: 'n8n Webhook', sub: 'Payload Normalized' },
  { id: 3, label: 'OpenClaw Agent', sub: 'Staging UI Probed' },
  { id: 4, label: 'RAG + MCP Server', sub: 'Root Cause Cited' },
  { id: 5, label: 'Human Gate Ready', sub: '1-Tap Heal Armed' },
];

export function OverviewView({
  services,
  incidents,
  onSelectIncident,
  onInjectServiceFault,
  simulationStep,
  isSimulating,
  role,
  searchQuery,
}: OverviewViewProps) {
  const [severityFilter, setSeverityFilter] = useState<'ALL' | Severity>('ALL');

  const openIncidents = incidents.filter((i) => i.status !== 'RESOLVED');
  const resolvedIncidents = incidents.filter((i) => i.status === 'RESOLVED');
  const avgMttr =
    resolvedIncidents.length > 0
      ? (
          resolvedIncidents.reduce((acc, item) => acc + (item.mttrMinutes || 3.5), 0) /
          resolvedIncidents.length
        ).toFixed(1)
      : '3.4';

  const filteredIncidents = incidents.filter((inc) => {
    const matchesSeverity = severityFilter === 'ALL' || inc.severity === severityFilter;
    const q = searchQuery.toLowerCase().trim();
    const matchesQuery =
      !q ||
      inc.id.toLowerCase().includes(q) ||
      inc.serviceName.toLowerCase().includes(q) ||
      inc.title.toLowerCase().includes(q) ||
      inc.errorMessage.toLowerCase().includes(q);
    return matchesSeverity && matchesQuery;
  });

  const filteredServices = services.filter((svc) => {
    const q = searchQuery.toLowerCase().trim();
    return !q || svc.name.toLowerCase().includes(q) || svc.environment.toLowerCase().includes(q);
  });

  return (
    <div className="space-y-6">
      {/* Live Simulation Pipeline Stepper (shows when running or just completed) */}
      {(isSimulating || simulationStep > 0) && (
        <motion.div
          initial={{ opacity: 0, y: -12 }}
          animate={{ opacity: 1, y: 0 }}
          className="glass-panel rounded-2xl p-4 border-cyan-500/35"
        >
          <div className="flex items-center justify-between mb-3">
            <div className="flex items-center gap-2 text-xs font-semibold text-cyan-300">
              <Sparkles className={`h-4 w-4 ${isSimulating ? 'animate-spin' : ''}`} />
              <span>
                {isSimulating
                  ? 'Live Autonomous Triage Pipeline Executing...'
                  : 'Autonomous Pipeline Completed — Open Incident Drawer to Approve Self-Heal'}
              </span>
            </div>
            <span className="font-mono text-[11px] text-slate-400">
              Step {Math.min(simulationStep, 5)} / 5
            </span>
          </div>
          <div className="grid grid-cols-1 sm:grid-cols-5 gap-2.5">
            {PIPELINE_STEPS.map((step) => {
              const done = simulationStep >= step.id;
              const current = isSimulating && simulationStep === step.id;
              return (
                <div
                  key={step.id}
                  className={`rounded-xl border px-3 py-2.5 transition-all ${
                    done
                      ? 'border-cyan-500/50 bg-cyan-500/10 text-cyan-100'
                      : 'border-slate-800 bg-slate-900/50 text-slate-500'
                  }`}
                >
                  <div className="flex items-center justify-between text-[11px] font-semibold">
                    <span>
                      0{step.id}. {step.label}
                    </span>
                    {done && (
                      <span
                        className={`h-2 w-2 rounded-full ${
                          current ? 'bg-amber-400 animate-ping' : 'bg-emerald-400'
                        }`}
                      />
                    )}
                  </div>
                  <p className="text-[10px] mt-1 opacity-80">{step.sub}</p>
                </div>
              );
            })}
          </div>
        </motion.div>
      )}

      {/* 4 Animated KPI Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-4">
        {[
          {
            label: 'Monitored Microservices',
            value: `${services.filter((s) => s.status === 'HEALTHY').length}/${services.length}`,
            sub: 'Healthy in Docker Mesh',
            icon: Server,
            accent: 'from-cyan-500/20 to-blue-500/5 border-cyan-500/30 text-cyan-300',
          },
          {
            label: 'Active Incidents',
            value: String(openIncidents.length),
            sub: `${incidents.filter((i) => i.severity === 'CRITICAL' && i.status !== 'RESOLVED').length} Critical awaiting approval`,
            icon: ShieldAlert,
            accent:
              openIncidents.length > 0
                ? 'from-rose-500/20 to-orange-500/5 border-rose-500/35 text-rose-300'
                : 'from-emerald-500/20 to-teal-500/5 border-emerald-500/30 text-emerald-300',
          },
          {
            label: 'Mean Time to Resolve',
            value: `${avgMttr}m`,
            sub: '78% faster vs manual triage',
            icon: Clock,
            accent: 'from-emerald-500/20 to-cyan-500/5 border-emerald-500/30 text-emerald-300',
          },
          {
            label: 'RAG + MCP Accuracy',
            value: '96.4%',
            sub: 'Grounded runbook citations',
            icon: Cpu,
            accent: 'from-violet-500/20 to-indigo-500/5 border-violet-500/30 text-violet-300',
          },
        ].map((kpi, idx) => {
          const Icon = kpi.icon;
          return (
            <motion.div
              key={kpi.label}
              initial={{ opacity: 0, y: 16 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ delay: idx * 0.06 }}
              className={`glass-panel glass-panel-hover rounded-2xl p-4 bg-gradient-to-br ${kpi.accent}`}
            >
              <div className="flex items-center justify-between">
                <span className="text-xs font-medium text-slate-300">{kpi.label}</span>
                <div className="rounded-lg bg-slate-900/70 p-2 border border-slate-700/60">
                  <Icon className="h-4 w-4" />
                </div>
              </div>
              <div className="mt-3 text-2xl font-bold tracking-tight text-white">{kpi.value}</div>
              <p className="mt-1 text-[11px] text-slate-400">{kpi.sub}</p>
            </motion.div>
          );
        })}
      </div>

      {/* Service Mesh Health Grid */}
      <section className="glass-panel rounded-2xl p-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 mb-4">
          <div>
            <h2 className="text-base font-semibold text-white flex items-center gap-2">
              <Database className="h-4 w-4 text-cyan-400" />
              Live Service Mesh Telemetry
            </h2>
            <p className="text-xs text-slate-400">
              Click &ldquo;Inject Fault&rdquo; on any healthy service to test n8n + OpenClaw + MCP triage live.
            </p>
          </div>
          <span className="text-[11px] font-mono text-slate-400">Polling interval: 5s</span>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-5 gap-3.5">
          {filteredServices.map((svc, idx) => {
            const statusColor =
              svc.status === 'HEALTHY'
                ? 'text-emerald-300 bg-emerald-500/15 border-emerald-500/35'
                : svc.status === 'DEGRADED'
                ? 'text-amber-300 bg-amber-500/15 border-amber-500/35'
                : 'text-rose-300 bg-rose-500/15 border-rose-500/40';

            const dotColor =
              svc.status === 'HEALTHY'
                ? 'bg-emerald-400'
                : svc.status === 'DEGRADED'
                ? 'bg-amber-400'
                : 'bg-rose-500';

            return (
              <motion.div
                key={svc.id}
                initial={{ opacity: 0, scale: 0.97 }}
                animate={{ opacity: 1, scale: 1 }}
                transition={{ delay: idx * 0.04 }}
                className="rounded-xl border border-slate-800/90 bg-slate-900/55 p-3.5 flex flex-col justify-between hover:border-cyan-500/35 transition-colors"
              >
                <div>
                  <div className="flex items-start justify-between gap-2">
                    <div>
                      <h3 className="text-sm font-semibold text-white">{svc.name}</h3>
                      <span className="text-[10px] font-mono text-slate-400">
                        {svc.environment} · {svc.version}
                      </span>
                    </div>
                    <span
                      className={`inline-flex items-center gap-1.5 rounded-full border px-2 py-0.5 text-[10px] font-semibold ${statusColor}`}
                    >
                      <span
                        className={`h-1.5 w-1.5 rounded-full ${dotColor} ${
                          svc.status !== 'HEALTHY' ? 'animate-ping' : ''
                        }`}
                      />
                      {svc.status}
                    </span>
                  </div>

                  {/* Resource Bars */}
                  <div className="mt-3.5 space-y-2 text-[11px]">
                    <div>
                      <div className="flex justify-between text-slate-400 mb-0.5">
                        <span>CPU</span>
                        <span className="font-mono text-slate-200">{svc.cpuPercent}%</span>
                      </div>
                      <div className="h-1.5 rounded-full bg-slate-800 overflow-hidden">
                        <div
                          className={`h-full rounded-full transition-all duration-500 ${
                            svc.cpuPercent > 75
                              ? 'bg-rose-500'
                              : svc.cpuPercent > 55
                              ? 'bg-amber-400'
                              : 'bg-cyan-400'
                          }`}
                          style={{ width: `${svc.cpuPercent}%` }}
                        />
                      </div>
                    </div>

                    <div className="flex items-center justify-between pt-1 text-slate-400">
                      <span>p95 Latency</span>
                      <span
                        className={`font-mono font-medium ${
                          svc.latencyMs > 1000
                            ? 'text-rose-400'
                            : svc.latencyMs > 200
                            ? 'text-amber-300'
                            : 'text-emerald-300'
                        }`}
                      >
                        {svc.latencyMs} ms
                      </span>
                    </div>
                  </div>
                </div>

                <button
                  onClick={() => onInjectServiceFault(svc)}
                  disabled={role === 'Viewer' || svc.status === 'DOWN'}
                  className={`mt-3 w-full rounded-lg py-1.5 text-[11px] font-semibold border transition-all cursor-pointer ${
                    role === 'Viewer' || svc.status === 'DOWN'
                      ? 'border-slate-800 bg-slate-950/40 text-slate-500 cursor-not-allowed'
                      : 'border-rose-500/30 bg-rose-500/10 text-rose-300 hover:bg-rose-500/20'
                  }`}
                >
                  {svc.status === 'DOWN' ? 'Incident Active' : 'Inject Fault'}
                </button>
              </motion.div>
            );
          })}
        </div>
      </section>

      {/* Live Incident Feed */}
      <section className="glass-panel rounded-2xl p-5">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 mb-4">
          <div>
            <h2 className="text-base font-semibold text-white flex items-center gap-2">
              <Zap className="h-4 w-4 text-amber-400" />
              Autonomous Incident Triage Feed
            </h2>
            <p className="text-xs text-slate-400">
              Select any incident to inspect RAG citations, MCP tool logs, OpenClaw UI verification &amp; approve self-heal.
            </p>
          </div>

          <div className="flex items-center gap-1.5 flex-wrap">
            {(['ALL', 'CRITICAL', 'HIGH', 'MEDIUM'] as const).map((sev) => (
              <button
                key={sev}
                onClick={() => setSeverityFilter(sev)}
                className={`rounded-lg px-2.5 py-1 text-[11px] font-semibold border transition-colors cursor-pointer ${
                  severityFilter === sev
                    ? 'border-cyan-500/50 bg-cyan-500/15 text-cyan-200'
                    : 'border-slate-800 bg-slate-900/60 text-slate-400 hover:text-slate-200'
                }`}
              >
                {sev}
              </button>
            ))}
          </div>
        </div>

        <div className="space-y-3">
          {filteredIncidents.map((inc) => {
            const isResolved = inc.status === 'RESOLVED';
            const sevStyles =
              inc.severity === 'CRITICAL'
                ? 'bg-rose-500/15 text-rose-300 border-rose-500/40'
                : inc.severity === 'HIGH'
                ? 'bg-amber-500/15 text-amber-300 border-amber-500/40'
                : 'bg-blue-500/15 text-blue-300 border-blue-500/40';

            return (
              <motion.div
                key={inc.id}
                layout
                initial={{ opacity: 0, y: 10 }}
                animate={{ opacity: 1, y: 0 }}
                onClick={() => onSelectIncident(inc)}
                className="group rounded-xl border border-slate-800/90 bg-slate-900/50 p-4 hover:border-cyan-500/45 hover:bg-slate-900/80 transition-all cursor-pointer"
              >
                <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-3">
                  <div className="space-y-1.5">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="font-mono text-xs font-semibold text-cyan-300">{inc.id}</span>
                      <span className={`rounded-full border px-2 py-0.5 text-[10px] font-semibold ${sevStyles}`}>
                        {inc.severity}
                      </span>
                      <span className="rounded-md bg-slate-800 px-2 py-0.5 font-mono text-[11px] text-slate-300">
                        {inc.serviceName}
                      </span>
                      <span
                        className={`inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold border ${
                          isResolved
                            ? 'bg-emerald-500/15 text-emerald-300 border-emerald-500/35'
                            : 'bg-amber-500/15 text-amber-200 border-amber-500/35'
                        }`}
                      >
                        {isResolved ? (
                          <CheckCircle2 className="h-3 w-3" />
                        ) : (
                          <AlertTriangle className="h-3 w-3" />
                        )}
                        {inc.status.replace('_', ' ')}
                      </span>
                    </div>

                    <h3 className="text-sm font-semibold text-white group-hover:text-cyan-200 transition-colors">
                      {inc.title}
                    </h3>
                    <p className="font-mono text-[11px] text-slate-400 line-clamp-1">{inc.errorMessage}</p>
                  </div>

                  <div className="flex items-center justify-between lg:justify-end gap-4 shrink-0">
                    <div className="text-left lg:text-right">
                      <div className="text-[11px] text-slate-400">Detected {inc.detectedAt}</div>
                      <div className="text-[11px] font-mono text-violet-300">
                        {inc.ragCitations.length} RAG citations · {inc.mcpTraces.length} MCP calls
                      </div>
                    </div>
                    <div className="rounded-lg border border-slate-700/80 bg-slate-800/70 p-2 text-slate-300 group-hover:border-cyan-500/50 group-hover:text-cyan-300 transition-colors">
                      <ArrowUpRight className="h-4 w-4" />
                    </div>
                  </div>
                </div>
              </motion.div>
            );
          })}
        </div>
      </section>
    </div>
  );
}
