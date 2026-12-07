# AegisOps Web – UI Design System & Animation Spec

## 1. Color Palette (Mission-Control Dark Cyber Theme)
* **Primary Canvas:** `#050814` (Deep Obsidian Space)
* **Elevated Surface / Glass Cards:** `rgba(13, 19, 38, 0.72)` with `backdrop-blur-xl` and `1px solid rgba(148, 163, 184, 0.14)`
* **Primary Accent (AI / Telemetry):** Electric Cyan `#06b6d4` $\rightarrow$ Indigo `#6366f1` gradient
* **Status Semantic Colors:**
  * `Healthy / Resolved`: Emerald `#10b981`
  * `Degraded / Warning`: Amber `#f59e0b`
  * `Critical / Outage`: Crimson `#ef4444`
  * `MCP / Agent Active`: Violet `#a855f7`

## 2. Motion & Micro-Interactions (`framer-motion` + CSS)
* **Staggered Entrance:** KPI cards and Service Health nodes animate sequentially on load.
* **Live Heartbeat Pulse:** Real-time pulsing rings on healthy/critical services and active n8n nodes.
* **Pipeline Step-Through Animation:** Simulating a crash animates stage-by-stage (`Webhook` $\rightarrow$ `n8n` $\rightarrow$ `OpenClaw` $\rightarrow$ `RAG + MCP` $\rightarrow$ `Approval Ready`).
* **Slide-Over Triage Drawer:** Smooth spring transition when inspecting an incident's RAG citations, MCP tool calls, and OpenClaw DOM verification snapshot.
