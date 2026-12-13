# Travora AI Backend

Node.js (v24+) + TypeScript + **Supabase (PostgreSQL + `pgvector`)** / SQLite REST API, Vector RAG Knowledge Base, Greedy Minimum-Cashflow Settlement Engine, OpenClaw Weather Probe, n8n Webhooks, and Custom MCP Server.

## Supabase Setup (Recommended)

1. Create a free project on [Supabase](https://supabase.com).
2. Open **Project Settings → Database → Connection string (URI)** (or Transaction Pooler URI) and copy it.
3. Create `backend/.env` from `.env.example` and paste your URI into `DATABASE_URL`:
   ```env
   DATABASE_URL=postgresql://postgres.<project-ref>:<password>@aws-0-ap-south-1.pooler.supabase.com:6543/postgres
   ```
4. Run schema initialization, seed initial data, and verify all 9 Supabase tables + `pgvector`:
   ```powershell
   cd backend
   npm run db:setup
   ```
   *(Or paste [supabase/schema.sql](./supabase/schema.sql) directly in the Supabase SQL Editor. If `DATABASE_URL` is left empty, the backend seamlessly falls back to local SQLite at `DB_PATH`.)*

## Quick Start

```powershell
cd backend
npm install
npm run dev
```

Server starts on `http://localhost:8000` by default (`GET /health`).

## Run Type-Check & Automated Tests

```powershell
cd backend
npm run build
npm test
```

## Run Standalone MCP Server (stdio)

```powershell
cd backend
npm run mcp
```

Exposes 5 MCP tools:
1. `get_trip_itinerary`
2. `add_trip_expense`
3. `calculate_min_settlement`
4. `replan_weather_conflict`
5. `update_packing_checklist`

## Seeded Demo Credentials

| Role | Email | Password |
| :--- | :--- | :--- |
| `Organizer` | `utkarsh@travora.ai` | `travora-demo-pass` |
| `Member` | `rohan@travora.ai` | `travora-demo-pass` |
| `Guest` | `guest@travora.ai` | `travora-demo-pass` |
