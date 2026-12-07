export type UserRole = 'Admin' | 'DevOps Engineer' | 'Viewer';

export type NavTab = 'overview' | 'runbooks' | 'triage' | 'automation' | 'analytics';

export type Severity = 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW';

export type IncidentStatus = 'OPEN' | 'TRIAGING' | 'AWAITING_APPROVAL' | 'RESOLVED';

export type ServiceStatus = 'HEALTHY' | 'DEGRADED' | 'DOWN';

export interface ServiceItem {
  id: string;
  name: string;
  environment: 'production' | 'staging';
  status: ServiceStatus;
  latencyMs: number;
  uptimePercent: number;
  cpuPercent: number;
  memoryPercent: number;
  version: string;
  containerName: string;
  endpoint: string;
}

export interface RagCitation {
  id: string;
  title: string;
  similarity: number;
  excerpt: string;
  recommendedCommand: string;
  sourceFile: string;
}

export interface McpToolTrace {
  toolName:
    | 'fetch_service_logs'
    | 'query_db_health'
    | 'get_recent_git_commits'
    | 'trigger_container_restart';
  status: 'SUCCESS' | 'BLOCKED_PENDING_APPROVAL' | 'EXECUTED';
  durationMs: number;
  timestamp: string;
  outputPreview: string;
}

export interface OpenClawReport {
  targetUrl: string;
  httpStatus: number;
  checkPassed: boolean;
  domSummary: string;
  consoleErrors: string[];
  failedSelector: string;
  capturedAt: string;
  flowTested: string;
}

export interface Incident {
  id: string;
  serviceId: string;
  serviceName: string;
  title: string;
  errorMessage: string;
  severity: Severity;
  status: IncidentStatus;
  detectedAt: string;
  resolvedAt?: string;
  mttrMinutes?: number;
  aiRootCause: string;
  suggestedFix: string;
  ragCitations: RagCitation[];
  mcpTraces: McpToolTrace[];
  openClawReport: OpenClawReport;
  n8nExecutionId: string;
}

export interface RunbookItem {
  id: string;
  title: string;
  category: string;
  tags: string[];
  chunksCount: number;
  lastUpdated: string;
  summary: string;
  remediationSteps: string[];
}

export interface AutomationRule {
  id: string;
  name: string;
  trigger: string;
  channel: string;
  enabled: boolean;
  executions24h: number;
}
