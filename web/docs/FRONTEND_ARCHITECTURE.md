# AegisOps Web Command Center – Frontend Architecture

## 1. Overview
The **AegisOps Web Command Center** is the primary SRE operations interface built with **Next.js (App Router)**, **TypeScript**, **Tailwind CSS**, **Framer Motion**, and **Lucide Icons**. It connects to the AegisOps backend (FastAPI / REST) and orchestrates visibility across **n8n**, **OpenClaw**, **RAG (`pgvector`)**, and the **Custom MCP Server**.

## 2. Folder Structure (`web/src/`)
```text
src/
├── app/
│   ├── layout.tsx          # Root dark cyber-SRE shell & metadata
│   ├── page.tsx            # Main AegisOps Command Center (6 interactive tabs/modules)
│   └── globals.css         # Custom animations, glassmorphism & cyber grid utilities
├── components/
│   ├── SidebarNav.tsx      # Animated navigation rail + RBAC role switcher
│   ├── TopTelemetryBar.tsx # Live system heartbeat, search, Simulate Crash button
│   ├── OverviewView.tsx    # KPI cards, Service Health Grid, Live Incident Feed
│   ├── IncidentDrawer.tsx  # Slide-over AI Triage Drawer (RAG + MCP + OpenClaw + 1-Tap Heal)
│   ├── RunbooksView.tsx    # RAG Knowledge Base & Vector Similarity Tester
│   ├── TriageConsole.tsx   # Live Custom MCP Server tool trace & agent console
│   ├── AutomationView.tsx  # n8n Workflow visualizer & OpenClaw synthetic monitor
│   └── AnalyticsView.tsx   # MTTR trends, severity distribution & SLA charts
├── data/
│   └── mockTelemetry.ts    # Typed domain models + realistic initial SRE telemetry & simulation engine
└── types/
    └── aegisops.ts         # TypeScript interfaces for Services, Incidents, RAG, MCP, RBAC
```

## 3. RBAC Permissions Matrix (Frontend Enforcement)
| Action | Admin | DevOps Engineer | Viewer |
| :--- | :---: | :---: | :---: |
| View Services, Incidents, Analytics | Yes | Yes | Yes |
| Trigger Simulate Crash / Triage | Yes | Yes | No |
| Approve Self-Heal (Container Restart) | Yes | Yes | No |
| Add / Modify RAG Runbooks | Yes | Yes | No |
| Toggle n8n / Alert Rules | Yes | No | No |

## 4. API Integration Contract
The frontend state layer is structured so every action (`simulateCrash`, `approveSelfHeal`, `searchRunbooks`, `runMcpTool`) maps 1-to-1 to the FastAPI backend endpoints (`/api/services`, `/api/incidents/webhook`, `/api/incidents/{id}/triage`, `/api/incidents/{id}/approve-heal`, `/api/runbooks/search`, `/api/analytics/mttr`).
