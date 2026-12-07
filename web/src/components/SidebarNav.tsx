'use client';

import React from 'react';
import { motion } from 'framer-motion';
import {
  Activity,
  BarChart3,
  BookOpen,
  Bot,
  Cpu,
  ShieldAlert,
  ShieldCheck,
  UserCheck,
  Workflow,
} from 'lucide-react';
import { NavTab, UserRole } from '@/types/aegisops';

interface SidebarNavProps {
  activeTab: NavTab;
  onSelectTab: (tab: NavTab) => void;
  role: UserRole;
  onChangeRole: (role: UserRole) => void;
  openIncidentCount: number;
}

const NAV_ITEMS: { id: NavTab; label: string; icon: React.ComponentType<{ className?: string }>; badge?: string }[] = [
  { id: 'overview', label: 'Command Overview', icon: Activity },
  { id: 'runbooks', label: 'RAG Runbook KB', icon: BookOpen, badge: 'pgvector' },
  { id: 'triage', label: 'MCP Triage Console', icon: Cpu, badge: '4 tools' },
  { id: 'automation', label: 'n8n & OpenClaw', icon: Workflow },
  { id: 'analytics', label: 'MTTR Analytics', icon: BarChart3 },
];

const ROLES: UserRole[] = ['Admin', 'DevOps Engineer', 'Viewer'];

export function SidebarNav({
  activeTab,
  onSelectTab,
  role,
  onChangeRole,
  openIncidentCount,
}: SidebarNavProps) {
  return (
    <aside className="w-full lg:w-72 shrink-0 lg:min-h-screen border-b lg:border-b-0 lg:border-r border-slate-800/80 bg-[#060a18]/90 backdrop-blur-xl flex flex-col justify-between p-4 lg:p-5">
      <div>
        {/* Brand Header */}
        <div className="flex items-center justify-between mb-7 px-1">
          <div className="flex items-center gap-3">
            <div className="relative flex h-10 w-10 items-center justify-center rounded-xl bg-gradient-to-br from-cyan-400 via-blue-500 to-indigo-600 shadow-lg shadow-cyan-500/25">
              <ShieldAlert className="h-5 w-5 text-white" />
              <span className="absolute -top-1 -right-1 flex h-3 w-3">
                <span className="animate-ping absolute inline-flex h-full w-full rounded-full bg-emerald-400 opacity-75" />
                <span className="relative inline-flex rounded-full h-3 w-3 bg-emerald-400 border-2 border-[#060a18]" />
              </span>
            </div>
            <div>
              <div className="flex items-center gap-2">
                <span className="text-lg font-bold tracking-tight text-white">AegisOps</span>
                <span className="rounded-full bg-cyan-500/15 px-2 py-0.5 text-[10px] font-mono font-semibold text-cyan-300 border border-cyan-500/30">
                  v2.6
                </span>
              </div>
              <p className="text-[11px] text-slate-400">AI SRE & Self-Heal Copilot</p>
            </div>
          </div>
        </div>

        {/* Navigation Links */}
        <nav className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-1 gap-1.5">
          {NAV_ITEMS.map((item) => {
            const Icon = item.icon;
            const isActive = activeTab === item.id;
            return (
              <button
                key={item.id}
                onClick={() => onSelectTab(item.id)}
                className={`relative flex items-center justify-between rounded-xl px-3.5 py-2.5 text-sm font-medium transition-colors cursor-pointer ${
                  isActive ? 'text-white' : 'text-slate-400 hover:text-slate-200 hover:bg-slate-800/40'
                }`}
              >
                {isActive && (
                  <motion.div
                    layoutId="activeNavPill"
                    transition={{ type: 'spring', stiffness: 360, damping: 30 }}
                    className="absolute inset-0 rounded-xl bg-gradient-to-r from-cyan-500/20 via-blue-500/15 to-indigo-500/15 border border-cyan-500/35 shadow-inner"
                  />
                )}
                <span className="relative z-10 flex items-center gap-2.5">
                  <Icon className={`h-4 w-4 ${isActive ? 'text-cyan-400' : 'text-slate-400'}`} />
                  <span>{item.label}</span>
                </span>
                {item.id === 'overview' && openIncidentCount > 0 ? (
                  <span className="relative z-10 rounded-full bg-rose-500/20 px-2 py-0.5 text-[11px] font-semibold text-rose-300 border border-rose-500/40">
                    {openIncidentCount}
                  </span>
                ) : item.badge ? (
                  <span className="relative z-10 hidden lg:inline-block rounded-md bg-slate-800/90 px-1.5 py-0.5 text-[10px] font-mono text-slate-300 border border-slate-700/70">
                    {item.badge}
                  </span>
                ) : null}
              </button>
            );
          })}
        </nav>

        {/* Live AI Stack Health Mini Card */}
        <div className="mt-6 hidden lg:block rounded-2xl border border-slate-800/90 bg-slate-900/50 p-3.5">
          <div className="flex items-center gap-2 text-xs font-semibold text-slate-200 mb-2.5">
            <Bot className="h-4 w-4 text-violet-400" />
            <span>Autonomous Stack Mesh</span>
          </div>
          <div className="space-y-2 text-[11px]">
            {[
              { name: 'n8n Webhook Engine', state: 'Listening :5678', color: 'bg-emerald-400' },
              { name: 'Custom MCP Server', state: '4 Tools Ready', color: 'bg-cyan-400' },
              { name: 'OpenClaw Browser', state: 'Headless Armed', color: 'bg-violet-400' },
              { name: 'pgvector RAG Index', state: '50 Chunks Live', color: 'bg-blue-400' },
            ].map((node) => (
              <div key={node.name} className="flex items-center justify-between text-slate-400">
                <span className="flex items-center gap-2">
                  <span className={`h-1.5 w-1.5 rounded-full ${node.color}`} />
                  {node.name}
                </span>
                <span className="font-mono text-[10px] text-slate-300">{node.state}</span>
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* RBAC Role Switcher */}
      <div className="mt-5 lg:mt-6 rounded-2xl border border-slate-800 bg-slate-900/65 p-3.5">
        <div className="flex items-center justify-between mb-2">
          <span className="flex items-center gap-1.5 text-xs font-semibold text-slate-200">
            <UserCheck className="h-3.5 w-3.5 text-cyan-400" />
            RBAC Active Role
          </span>
          <ShieldCheck className="h-3.5 w-3.5 text-emerald-400" />
        </div>
        <div className="grid grid-cols-3 lg:grid-cols-1 gap-1.5">
          {ROLES.map((r) => {
            const active = role === r;
            return (
              <button
                key={r}
                onClick={() => onChangeRole(r)}
                className={`text-left rounded-lg px-2.5 py-1.5 text-xs font-medium transition-all cursor-pointer border ${
                  active
                    ? 'bg-cyan-500/15 text-cyan-200 border-cyan-500/40'
                    : 'bg-slate-950/40 text-slate-400 border-slate-800/80 hover:text-slate-200'
                }`}
              >
                {r}
              </button>
            );
          })}
        </div>
        <p className="mt-2 text-[10px] leading-relaxed text-slate-400">
          {role === 'Viewer'
            ? 'Read-only access: Self-Heal approval & fault injection locked.'
            : role === 'DevOps Engineer'
            ? 'Can triage incidents, add runbooks & approve container restarts.'
            : 'Full root privileges including n8n automation rules & RBAC.'}
        </p>
      </div>
    </aside>
  );
}
