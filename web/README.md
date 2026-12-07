# AegisOps Web Command Center (`/web`)

**AegisOps** ka primary SRE Command Center — built with **Next.js (App Router)**, **TypeScript**, **Tailwind CSS v4**, **Framer Motion**, and **Lucide React**.

## Included Documentation
* [`docs/FRONTEND_ARCHITECTURE.md`](./docs/FRONTEND_ARCHITECTURE.md) — Folder structure, RBAC permissions matrix, and FastAPI backend integration contract.
* [`docs/UI_DESIGN_SYSTEM.md`](./docs/UI_DESIGN_SYSTEM.md) — Dark cyber-SRE color palette, glassmorphism tokens, and motion specifications.

## Key Modules Implemented in Web UI
1. **Auth & RBAC Switcher:** Role-based permission enforcement (`Admin`, `DevOps Engineer`, `Viewer`).
2. **Service Health & Live Incident Monitor:** Interactive service cards, live latency/uptime telemetry, and **Simulate Crash** pipeline trigger (`Webhook -> n8n -> OpenClaw -> RAG + MCP -> Approval`).
3. **AI Triage Slide-Over Drawer:** Displays RAG runbook citations (`pgvector` similarity %), Custom MCP Server tool outputs (`fetch_service_logs`, `query_db_health`, `get_recent_git_commits`, `trigger_container_restart`), OpenClaw staging UI verification snapshot, and **1-Tap Approve Self-Heal**.
4. **Runbook & Postmortem Knowledge Base (RAG):** Searchable vector knowledge base + Add Runbook modal.
5. **MCP & AI Triage Console:** Live tool execution inspector for the Custom MCP Server.
6. **n8n Automation & OpenClaw Pipeline:** Visual workflow status & rule configuration.
7. **MTTR & Reliability Analytics:** Interactive SVG trend charts and severity breakdown.

## Run Locally
```powershell
cd "c:\Users\Asus\OneDrive\Desktop\Winter School\web"
npm install
npm run dev
```
Open **http://localhost:3000** in your browser.
