'use client';

import React, { useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { CheckCircle2 } from 'lucide-react';
import { AnalyticsView } from '@/components/AnalyticsView';
import { AutomationView } from '@/components/AutomationView';
import { IncidentDrawer } from '@/components/IncidentDrawer';
import { OverviewView } from '@/components/OverviewView';
import { RunbooksView } from '@/components/RunbooksView';
import { SidebarNav } from '@/components/SidebarNav';
import { TopTelemetryBar } from '@/components/TopTelemetryBar';
import { TriageConsole } from '@/components/TriageConsole';
import {
  INITIAL_AUTOMATION_RULES,
  INITIAL_INCIDENTS,
  INITIAL_RUNBOOKS,
  INITIAL_SERVICES,
} from '@/data/mockTelemetry';
import {
  AutomationRule,
  Incident,
  NavTab,
  RunbookItem,
  ServiceItem,
  UserRole,
} from '@/types/aegisops';

export default function AegisOpsDashboardPage() {
  const [activeTab, setActiveTab] = useState<NavTab>('overview');
  const [role, setRole] = useState<UserRole>('Admin');
  const [services, setServices] = useState<ServiceItem[]>(INITIAL_SERVICES);
  const [incidents, setIncidents] = useState<Incident[]>(INITIAL_INCIDENTS);
  const [runbooks, setRunbooks] = useState<RunbookItem[]>(INITIAL_RUNBOOKS);
  const [rules, setRules] = useState<AutomationRule[]>(INITIAL_AUTOMATION_RULES);
  const [selectedIncidentId, setSelectedIncidentId] = useState<string | null>(null);
  const [searchQuery, setSearchQuery] = useState('');
  const [isSimulating, setIsSimulating] = useState(false);
  const [simulationStep, setSimulationStep] = useState(0);
  const [toastMsg, setToastMsg] = useState<string | null>(null);

  const selectedIncident = incidents.find((i) => i.id === selectedIncidentId) ?? null;
  const openCount = incidents.filter((i) => i.status !== 'RESOLVED').length;

  const showToast = (msg: string) => {
    setToastMsg(msg);
    setTimeout(() => setToastMsg(null), 3600);
  };

  const triggerFaultSimulation = (targetService?: ServiceItem) => {
    if (isSimulating || role === 'Viewer') return;

    const svc =
      targetService ??
      services.find((s) => s.status === 'HEALTHY') ??
      services[0];

    setActiveTab('overview');
    setIsSimulating(true);
    setSimulationStep(1);

    // Step 1 -> Service marked DOWN
    setServices((prev) =>
      prev.map((s) =>
        s.id === svc.id ? { ...s, status: 'DOWN', latencyMs: 4950, cpuPercent: 94 } : s
      )
    );

    setTimeout(() => setSimulationStep(2), 550);
    setTimeout(() => setSimulationStep(3), 1150);
    setTimeout(() => setSimulationStep(4), 1750);
    setTimeout(() => {
      const newIncidentId = `INC-${Math.floor(2042 + Math.random() * 800)}`;
      const newInc: Incident = {
        id: newIncidentId,
        serviceId: svc.id,
        serviceName: svc.name,
        title: `Memory Leak & 502 Gateway Timeout on ${svc.name}`,
        errorMessage: `Container ${svc.containerName} exceeded 92% heap limit -> Upstream HTTP 502`,
        severity: 'CRITICAL',
        status: 'AWAITING_APPROVAL',
        detectedAt: 'Just now',
        n8nExecutionId: `n8n-exec-${Math.floor(88500 + Math.random() * 400)}`,
        aiRootCause: `MCP git log + container metrics detected unbounded buffer caching in ${svc.name} (${svc.version}). OpenClaw confirmed UI checkout/API failure on staging.`,
        suggestedFix: `Approve 1-tap restart of ${svc.containerName} and apply heap cap rollback.`,
        ragCitations: [
          {
            id: `rag-live-${Date.now()}`,
            title: 'Runbook #19: Container OOMKilled / 502 Recovery',
            similarity: 95,
            excerpt:
              'When heap allocation spikes >90% alongside 502 errors, recycle container and notify on-call engineer.',
            recommendedCommand: `docker restart ${svc.containerName}`,
            sourceFile: 'runbooks/container_oom_502.md',
          },
        ],
        mcpTraces: [
          {
            toolName: 'fetch_service_logs',
            status: 'SUCCESS',
            durationMs: 118,
            timestamp: 'Just now',
            outputPreview: `[ERROR] ${svc.name} -> HTTP 502 Upstream prematurely closed connection`,
          },
          {
            toolName: 'query_db_health',
            status: 'SUCCESS',
            durationMs: 69,
            timestamp: 'Just now',
            outputPreview: 'Database connections nominal (24/100). Fault isolated to application container.',
          },
          {
            toolName: 'get_recent_git_commits',
            status: 'SUCCESS',
            durationMs: 92,
            timestamp: 'Just now',
            outputPreview: `a7c4e12 (9m ago): "feat: enable in-memory response cache on ${svc.name}"`,
          },
          {
            toolName: 'trigger_container_restart',
            status: 'BLOCKED_PENDING_APPROVAL',
            durationMs: 0,
            timestamp: 'Awaiting Gate',
            outputPreview: `Waiting for ${role} approval to restart ${svc.containerName}.`,
          },
        ],
        openClawReport: {
          targetUrl: svc.endpoint,
          httpStatus: 502,
          checkPassed: false,
          domSummary: `OpenClaw probed ${svc.endpoint} -> HTTP 502 error screen captured.`,
          consoleErrors: [`502 Bad Gateway when calling ${svc.name}`],
          failedSelector: 'main[data-testid="app-shell"]',
          capturedAt: 'Just now',
          flowTested: `Synthetic Health & User Journey (${svc.name})`,
        },
      };

      setIncidents((prev) => [newInc, ...prev]);
      setSimulationStep(5);
      setIsSimulating(false);
      setSelectedIncidentId(newIncidentId);
      showToast(`${newIncidentId} triaged by n8n + OpenClaw + MCP! Ready for 1-Tap Heal.`);
    }, 2350);
  };

  const handleApproveHeal = (incidentId: string) => {
    const target = incidents.find((i) => i.id === incidentId);
    if (!target) return;

    setIncidents((prev) =>
      prev.map((inc) =>
        inc.id === incidentId
          ? {
              ...inc,
              status: 'RESOLVED',
              resolvedAt: 'Just now',
              mttrMinutes: 1.8,
              mcpTraces: inc.mcpTraces.map((t) =>
                t.toolName === 'trigger_container_restart'
                  ? {
                      ...t,
                      status: 'EXECUTED',
                      durationMs: 1420,
                      timestamp: 'Just now',
                      outputPreview: `Container restarted cleanly by ${role}. Health check returned 200 OK.`,
                    }
                  : t
              ),
              openClawReport: {
                ...inc.openClawReport,
                httpStatus: 200,
                checkPassed: true,
                domSummary: 'Post-heal OpenClaw verification passed: 200 OK.',
                consoleErrors: [],
              },
            }
          : inc
      )
    );

    setServices((prev) =>
      prev.map((svc) =>
        svc.id === target.serviceId
          ? { ...svc, status: 'HEALTHY', latencyMs: 44, cpuPercent: 26, memoryPercent: 42 }
          : svc
      )
    );

    showToast(`Self-Heal approved! ${target.serviceName} container restarted & verified healthy.`);
  };

  const handleAddRunbook = (rb: RunbookItem) => {
    setRunbooks((prev) => [rb, ...prev]);
    showToast(`Runbook "${rb.title}" embedded into pgvector index.`);
  };

  const handleToggleRule = (id: string) => {
    if (role !== 'Admin') return;
    setRules((prev) => prev.map((r) => (r.id === id ? { ...r, enabled: !r.enabled } : r)));
  };

  return (
    <div className="min-h-screen flex flex-col lg:flex-row">
      <SidebarNav
        activeTab={activeTab}
        onSelectTab={setActiveTab}
        role={role}
        onChangeRole={(newRole) => {
          setRole(newRole);
          showToast(`RBAC role switched to ${newRole}`);
        }}
        openIncidentCount={openCount}
      />

      <div className="flex-1 flex flex-col min-w-0">
        <TopTelemetryBar
          searchQuery={searchQuery}
          onSearchChange={setSearchQuery}
          onSimulateCrash={() => triggerFaultSimulation()}
          isSimulating={isSimulating}
          role={role}
          openCount={openCount}
        />

        <main className="flex-1 p-4 sm:p-6 lg:p-8 max-w-7xl w-full mx-auto">
          <AnimatePresence mode="wait">
            <motion.div
              key={activeTab}
              initial={{ opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0, y: -6 }}
              transition={{ duration: 0.2 }}
            >
              {activeTab === 'overview' && (
                <OverviewView
                  services={services}
                  incidents={incidents}
                  onSelectIncident={(inc) => setSelectedIncidentId(inc.id)}
                  onInjectServiceFault={(svc) => triggerFaultSimulation(svc)}
                  simulationStep={simulationStep}
                  isSimulating={isSimulating}
                  role={role}
                  searchQuery={searchQuery}
                />
              )}
              {activeTab === 'runbooks' && (
                <RunbooksView
                  runbooks={runbooks}
                  onAddRunbook={handleAddRunbook}
                  role={role}
                />
              )}
              {activeTab === 'triage' && <TriageConsole role={role} />}
              {activeTab === 'automation' && (
                <AutomationView
                  rules={rules}
                  onToggleRule={handleToggleRule}
                  role={role}
                />
              )}
              {activeTab === 'analytics' && <AnalyticsView incidents={incidents} />}
            </motion.div>
          </AnimatePresence>
        </main>
      </div>

      {/* Incident Slide-Over Triage Drawer */}
      <IncidentDrawer
        incident={selectedIncident}
        onClose={() => setSelectedIncidentId(null)}
        onApproveHeal={handleApproveHeal}
        role={role}
      />

      {/* Toast Notification */}
      <AnimatePresence>
        {toastMsg && (
          <motion.div
            initial={{ opacity: 0, y: 20, scale: 0.96 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: 20, scale: 0.96 }}
            className="fixed bottom-5 right-5 z-50 flex items-center gap-2.5 rounded-2xl border border-cyan-500/40 bg-[#0b1328]/95 backdrop-blur-xl px-4 py-3 text-xs font-medium text-cyan-100 shadow-2xl shadow-cyan-500/20"
          >
            <CheckCircle2 className="h-4 w-4 text-emerald-400 shrink-0" />
            <span>{toastMsg}</span>
          </motion.div>
        )}
      </AnimatePresence>
    </div>
  );
}
