# Travora AI

**Autonomous Travel Concierge, Live Weather Disruption Shield & Group FinTech Companion**

[![Download Android APK](https://img.shields.io/badge/Download%20App-Travora%20AI%20v1.0.0%20(.apk)-10B981?style=for-the-badge&logo=android&logoColor=white)](https://github.com/utkarshdharm977-hash/Travora-AI/releases/download/v1.0.0/Travora-AI-v1.0.0.apk)
[![Release](https://img.shields.io/github/v/release/utkarshdharm977-hash/Travora-AI?style=for-the-badge&color=3B82F6)](https://github.com/utkarshdharm977-hash/Travora-AI/releases/tag/v1.0.0)

> **Direct App Download:** Click **[Travora-AI-v1.0.0.apk](https://github.com/utkarshdharm977-hash/Travora-AI/releases/download/v1.0.0/Travora-AI-v1.0.0.apk)** (or the website link in the **About** sidebar) to download the Android APK directly.

---

## System Architecture

Travora AI combines a **Flutter Android mobile app**, a **Node.js + TypeScript API & MCP backend** (with **Supabase PostgreSQL/`pgvector`** and local **SQLite** fallback), **n8n automation workflows**, an **Evolution API WhatsApp gateway** in Docker, and a **Next.js web dashboard**.

*(See [`Travora_AI_Overall_Architecture.drawio`](./Travora_AI_Overall_Architecture.drawio) for the editable Draw.io architecture diagram.)*

```mermaid
flowchart LR
    Mobile["Flutter Android App (/app)"] -->|REST API + Auth| Backend["Node.js + TypeScript Backend (/backend)"]
    Web["Next.js Web Dashboard (/web)"] -->|Telemetry & Ops UI| Backend
    Backend -->|Vector RAG + Relational Data| DB[("Supabase PostgreSQL + pgvector / SQLite")]
    Backend -->|Live Forecast & Advisories| Weather["Weather & OpenClaw Probes"]
    Backend -->|5 Travel Tools| MCP["Custom MCP Server (stdio & HTTP)"]
    Mobile -->|Disruption / Check-in Triggers| N8N["n8n Workflows (/n8n)"]
    N8N -->|Webhooks & Replan| Backend
    Evolution["Evolution API WhatsApp Gateway (/evolution-docker)"] <-->|WhatsApp Webhook / Replies| N8N
    Evolution <-->|WhatsApp Group Sync| Backend
```

---

## Folder Architecture

```text
Travora-AI/
├── app/                                # Flutter Android & multi-platform companion app
│   ├── android/                        # Android Gradle config, manifest & native TripAlarmEngine
│   ├── assets/                         # App images & custom fonts (Outfit, PlayfairDisplay)
│   ├── lib/
│   │   ├── main.dart                   # App entry point & theme/navigation setup
│   │   ├── data/                       # Seeded trip data & destination catalog
│   │   ├── models/                     # Core Dart models (trips, itinerary, expenses, chat)
│   │   ├── screens/                    # Main app tabs & flows
│   │   │   ├── auth_screen.dart        # Login, registration & OTP password recovery
│   │   │   ├── home_shell.dart         # Main bottom-nav container
│   │   │   ├── explore_tab.dart        # AI trip planner & Weather Disruption Shield
│   │   │   ├── itinerary_tab.dart      # Day-by-day schedule & auto-replanned activities
│   │   │   ├── bookings_tab.dart       # Bookings & ticket scanning integration
│   │   │   ├── split_tab.dart          # Group expense splitting & UPI settlement UI
│   │   │   ├── rag_tab.dart            # Insider tips & tourist scam-shield search
│   │   │   ├── ai_chatbot_tab.dart     # Conversational AI travel assistant
│   │   │   └── agent_tab.dart          # n8n automation triggers, MCP console & safe check-in
│   │   ├── services/                   # API client, settlement engine, RAG, weather, voice & alarms
│   │   │   ├── backend_api_service.dart
│   │   │   ├── ai_assistant_service.dart
│   │   │   ├── settlement_engine.dart  # Greedy Minimum-Cashflow Graph Algorithm + UPI links
│   │   │   ├── scam_rag_engine.dart
│   │   │   ├── live_weather_service.dart
│   │   │   ├── local_guide_service.dart
│   │   │   ├── n8n_service.dart
│   │   │   ├── group_trip_sync_service.dart
│   │   │   ├── ticket_parser_service.dart
│   │   │   ├── trip_alarm_service.dart
│   │   │   └── voice_call_service.dart
│   │   └── widgets/                    # Reusable glassmorphism UI sheets, rings, scanners & animations
│   ├── test/                           # Flutter unit & widget tests
│   └── pubspec.yaml                    # Flutter dependencies & asset configuration
│
├── backend/                            # Express + TypeScript REST API, RAG, MCP & Settlement backend
│   ├── railway.json                    # Railway deployment build & healthcheck config
│   ├── supabase/
│   │   └── schema.sql                  # PostgreSQL + pgvector schema for Supabase
│   ├── src/
│   │   ├── server.ts                   # HTTP server bootstrap
│   │   ├── app.ts                      # Express middleware, CORS, Sentry & route wiring
│   │   ├── types.ts                    # Shared backend TypeScript interfaces
│   │   ├── db/                         # Database client (Postgres/SQLite), schema & setup verifier
│   │   ├── data/                       # Seeded users, trips & RAG knowledge guides
│   │   ├── middleware/                 # JWT authentication & RBAC middleware
│   │   ├── mcp/
│   │   │   └── server.ts               # Standalone stdio MCP server exposing 5 travel tools
│   │   ├── routes/                     # REST API route modules
│   │   │   ├── auth.ts                 # /api/auth (register, login, OTP, profile)
│   │   │   ├── trips.ts                # /api/trips (CRUD, itinerary, expenses, settlement, checklist)
│   │   │   ├── rag.ts                  # /api/rag (insider & scam-shield search)
│   │   │   ├── ai.ts                   # /api/ai (AI concierge endpoints)
│   │   │   ├── mcp.ts                  # /api/mcp (HTTP bridge for MCP tools)
│   │   │   ├── tickets.ts              # /api/tickets (ticket lookup & parsing)
│   │   │   ├── calls.ts                # /api/calls (Twilio voice call triggers)
│   │   │   ├── whatsapp.ts             # /api/whatsapp (WhatsApp chat sync & bot replies)
│   │   │   └── webhooks.ts             # /api (n8n & OpenClaw incoming webhooks)
│   │   └── services/                   # Core business logic
│   │       ├── authService.ts
│   │       ├── emailService.ts
│   │       ├── mcpService.ts
│   │       ├── ragService.ts
│   │       ├── settlementService.ts
│   │       ├── ticketLookupService.ts
│   │       ├── tripService.ts
│   │       ├── voiceCallService.ts
│   │       ├── weatherService.ts
│   │       └── whatsappChatService.ts
│   └── tests/                          # Node test suite (API, RAG, settlement, voice, WhatsApp)
│
├── evolution-docker/                   # Self-hosted WhatsApp gateway via Evolution API v2.3.7
│   ├── docker-compose.yml              # Postgres 15 + Redis + Evolution API containers
│   └── start-whatsapp-gateway.ps1      # PowerShell launcher for the local WhatsApp gateway
│
├── n8n/                                # Importable n8n automation workflows & setup guide
│   ├── tripcraft-workflow.json         # 7-node weather risk check, RAG+MCP replan & alert flow
│   ├── tripcraft-whatsapp-workflow.json
│   ├── tripcraft-evolution-whatsapp-workflow.json
│   └── README.md                       # n8n import & webhook testing instructions
│
├── web/                                # Next.js 16 + React 19 + Tailwind CSS v4 web dashboard
│   ├── docs/                           # Frontend architecture & UI design system docs
│   └── src/
│       ├── app/                        # Next.js App Router pages, global styles & Sentry hooks
│       ├── components/                 # Overview, TriageConsole, Runbooks, Automation & Analytics views
│       ├── data/                       # Telemetry & workflow seed data
│       └── types/                      # Frontend TypeScript definitions
│
├── .vscode/                            # Workspace launch & editor settings
└── Travora_AI_Overall_Architecture.drawio
```

---

## Core Modules & Capabilities

| Module | Directory | Highlights |
| :--- | :--- | :--- |
| **Android Companion App** | [`app/`](./app) | Material 3 UI, animated aurora glassmorphism, AI itinerary generator, Weather Disruption Shield, ticket scanner, voice calls & native trip alarms |
| **Group FinTech Settlement** | [`app/lib/services/settlement_engine.dart`](./app/lib/services/settlement_engine.dart), [`backend/src/services/settlementService.ts`](./backend/src/services/settlementService.ts) | Greedy Minimum-Cashflow Graph Algorithm minimizing peer-to-peer transfers with `upi://pay` deep links |
| **RAG Insider & Scam-Shield** | [`backend/src/services/ragService.ts`](./backend/src/services/ragService.ts) | Curated destination guides, local eats, permit rules & tourist scam alerts backed by `pgvector` / SQLite |
| **Custom MCP Server** | [`backend/src/mcp/server.ts`](./backend/src/mcp/server.ts) | Exposes 5 tools: `get_trip_itinerary`, `add_trip_expense`, `calculate_min_settlement`, `replan_weather_conflict`, `update_packing_checklist` |
| **Automation & WhatsApp** | [`n8n/`](./n8n), [`evolution-docker/`](./evolution-docker) | n8n Cloud webhook orchestration + Dockerized Evolution API for WhatsApp group trip alerts |
| **Web Command Dashboard** | [`web/`](./web) | Next.js App Router, Framer Motion, Tailwind CSS v4 & Sentry instrumentation |

---

## Quick Start

### 1. Backend API & MCP Server (`/backend`)
```powershell
cd backend
npm install
# Configure backend/.env from backend/.env.example (optional: falls back to SQLite if DATABASE_URL is empty)
npm run dev
```
- Health check: `GET http://localhost:8000/health`
- Run tests: `npm test`
- Run standalone stdio MCP server: `npm run mcp`

### 2. Flutter Android App (`/app`)
```powershell
cd app
flutter pub get
flutter run
```
To build a release APK:
```powershell
flutter build apk --release
```

### 3. WhatsApp Gateway (`/evolution-docker`) & n8n (`/n8n`)
- Start Evolution API (Postgres + Redis + Evolution API on port `8080`):
  ```powershell
  cd evolution-docker
  docker compose up -d
  ```
- Import `n8n/tripcraft-workflow.json` or `n8n/tripcraft-evolution-whatsapp-workflow.json` into n8n (see [`n8n/README.md`](./n8n/README.md)).

### 4. Web Dashboard (`/web`)
```powershell
cd web
npm install
npm run dev
```
Open `http://localhost:3000`.
