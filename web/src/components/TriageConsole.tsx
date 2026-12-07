'use client';

import React, { useState } from 'react';
import { motion } from 'framer-motion';
import { Cpu, Play, Shield, Terminal } from 'lucide-react';
import { UserRole } from '@/types/aegisops';

interface TriageConsoleProps {
  role: UserRole;
}

interface McpToolDef {
  name: string;
  description: string;
  argsSchema: string;
  sampleOutput: string;
  guardLevel: 'SAFE_READ' | 'HUMAN_APPROVAL_REQUIRED';
}

const MCP_TOOLS: McpToolDef[] = [
  {
    name: 'fetch_service_logs',
    description: 'Streams recent stdout/stderr container logs for a target microservice.',
    argsSchema: '{ "service_name": "checkout-api", "lines": 50 }',
    sampleOutput: `{
  "service": "checkout-api",
  "status": "ERROR",
  "matched_errors": 184,
  "tail": [
    "2026-12-06T11:18:01Z ERROR asyncpg: TooManyConnectionsError: sorry, too many clients already",
    "2026-12-06T11:18:02Z ERROR POST /api/checkout/confirm -> 502 Bad Gateway"
  ]
}`,
    guardLevel: 'SAFE_READ',
  },
  {
    name: 'query_db_health',
    description: 'Inspects PostgreSQL active connections, idle locks, and pgvector index status.',
    argsSchema: '{ "database": "aegisops_prod" }',
    sampleOutput: `{
  "active_connections": 99,
  "max_connections": 100,
  "idle_in_transaction": 41,
  "locks_waiting": 14,
  "pgvector_index": "healthy (50 embeddings)"
}`,
    guardLevel: 'SAFE_READ',
  },
  {
    name: 'get_recent_git_commits',
    description: 'Fetches last 5 commits from the service repository to detect risky deployments.',
    argsSchema: '{ "repo": "aegisops/checkout-api", "limit": 5 }',
    sampleOutput: `{
  "latest_commit": "9f3c2a1",
  "author": "dev-ops",
  "message": "perf: bump db pool_size to 45 for checkout-api",
  "changed_files": ["app/core/database.py"],
  "risk_flag": "HIGH_CONFIG_DRIFT"
}`,
    guardLevel: 'SAFE_READ',
  },
  {
    name: 'trigger_container_restart',
    description: 'Executes controlled Docker container restart after RBAC human approval.',
    argsSchema: '{ "container_name": "aegis-checkout-api", "approved_by": "Admin" }',
    sampleOutput: `{
  "action": "docker restart aegis-checkout-api",
  "exit_code": 0,
  "health_probe": "200 OK (48ms)",
  "status": "RECOVERED"
}`,
    guardLevel: 'HUMAN_APPROVAL_REQUIRED',
  },
];

export function TriageConsole({ role }: TriageConsoleProps) {
  const [selectedTool, setSelectedTool] = useState<McpToolDef>(MCP_TOOLS[0]);
  const [output, setOutput] = useState<string>(MCP_TOOLS[0].sampleOutput);
  const [running, setRunning] = useState(false);

  const canRestart = role === 'Admin' || role === 'DevOps Engineer';

  const handleInvokeTool = () => {
    if (selectedTool.guardLevel === 'HUMAN_APPROVAL_REQUIRED' && !canRestart) {
      setOutput(
        JSON.stringify(
          {
            error: 'RBAC_PERMISSION_DENIED',
            message: 'Viewer role cannot invoke trigger_container_restart(). Switch to Admin or DevOps Engineer.',
          },
          null,
          2
        )
      );
      return;
    }
    setRunning(true);
    setTimeout(() => {
      setOutput(selectedTool.sampleOutput);
      setRunning(false);
    }, 550);
  };

  return (
    <div className="space-y-6">
      <div className="glass-panel rounded-2xl p-5 flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold text-white flex items-center gap-2">
            <Cpu className="h-5 w-5 text-cyan-400" />
            Custom MCP Server Inspector &amp; Triage Console
          </h2>
          <p className="text-xs text-slate-400 mt-1">
            Interactive playground for the 4 Model Context Protocol tools exposed to the AegisOps AI Agent.
          </p>
        </div>
        <span className="inline-flex items-center gap-1.5 rounded-full border border-cyan-500/35 bg-cyan-500/10 px-3 py-1 font-mono text-[11px] text-cyan-300">
          MCP Protocol v1.0 · stdio/SSE
        </span>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-12 gap-5">
        {/* Left: Tool List */}
        <div className="lg:col-span-5 space-y-3">
          {MCP_TOOLS.map((tool) => {
            const active = selectedTool.name === tool.name;
            return (
              <motion.button
                key={tool.name}
                whileHover={{ x: 3 }}
                onClick={() => {
                  setSelectedTool(tool);
                  setOutput(tool.sampleOutput);
                }}
                className={`w-full text-left rounded-2xl border p-4 transition-all cursor-pointer ${
                  active
                    ? 'border-cyan-500/50 bg-cyan-500/10 shadow-lg shadow-cyan-500/10'
                    : 'border-slate-800 bg-slate-900/55 hover:border-slate-700'
                }`}
              >
                <div className="flex items-center justify-between gap-2">
                  <span className="font-mono text-xs font-bold text-cyan-300">{tool.name}()</span>
                  <span
                    className={`inline-flex items-center gap-1 rounded px-2 py-0.5 text-[10px] font-semibold ${
                      tool.guardLevel === 'HUMAN_APPROVAL_REQUIRED'
                        ? 'bg-amber-500/15 text-amber-300 border border-amber-500/30'
                        : 'bg-emerald-500/15 text-emerald-300 border border-emerald-500/30'
                    }`}
                  >
                    <Shield className="h-2.5 w-2.5" />
                    {tool.guardLevel === 'HUMAN_APPROVAL_REQUIRED' ? 'APPROVAL GATE' : 'SAFE READ'}
                  </span>
                </div>
                <p className="mt-1.5 text-xs text-slate-400">{tool.description}</p>
              </motion.button>
            );
          })}
        </div>

        {/* Right: Execution Terminal */}
        <div className="lg:col-span-7 glass-panel rounded-2xl p-5 flex flex-col justify-between">
          <div>
            <div className="flex items-center justify-between gap-2 pb-3 border-b border-slate-800">
              <div className="flex items-center gap-2 font-mono text-xs text-white">
                <Terminal className="h-4 w-4 text-emerald-400" />
                <span>mcp://aegisops-server/{selectedTool.name}</span>
              </div>
              <button
                onClick={handleInvokeTool}
                disabled={running}
                className="inline-flex items-center gap-1.5 rounded-xl bg-gradient-to-r from-cyan-500 to-indigo-600 px-3.5 py-1.5 text-xs font-semibold text-white hover:brightness-110 cursor-pointer"
              >
                <Play className={`h-3.5 w-3.5 ${running ? 'animate-spin' : ''}`} />
                <span>{running ? 'Invoking...' : 'Run MCP Tool'}</span>
              </button>
            </div>

            <div className="mt-4 space-y-3">
              <div>
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Input Arguments JSON
                </div>
                <pre className="rounded-xl border border-slate-800 bg-[#040711] p-3 font-mono text-xs text-cyan-300 overflow-x-auto">
                  {selectedTool.argsSchema}
                </pre>
              </div>

              <div>
                <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Tool Output Stream
                </div>
                <pre className="rounded-xl border border-slate-800 bg-[#040711] p-4 font-mono text-xs text-emerald-300 overflow-x-auto min-h-[210px]">
                  {running ? '// Executing MCP RPC call against live container mesh...' : output}
                </pre>
              </div>
            </div>
          </div>

          <p className="mt-4 text-[11px] text-slate-500">
            Active RBAC Role: <span className="text-slate-300 font-semibold">{role}</span> · Destructive MCP actions are enforced at both API &amp; MCP server layers.
          </p>
        </div>
      </div>
    </div>
  );
}
