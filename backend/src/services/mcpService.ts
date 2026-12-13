import crypto from 'node:crypto';
import { z } from 'zod';
import type { DbClient } from '../db/client.ts';
import type { RagService } from './ragService.ts';
import type { TripService } from './tripService.ts';

export const MCP_TOOL_DEFINITIONS = [
  {
    name: 'get_trip_itinerary',
    description: 'Fetch a trip plan including day-by-day activities, weather risk score, and group members.',
    inputSchema: {
      trip_id: z.string().min(1).describe('Trip ID, e.g. TRIP-GOA-2026'),
    },
  },
  {
    name: 'add_trip_expense',
    description: 'Log a group expense using structured fields or natural language (e.g. "Dinner 1800 paid by Rohan except Aman").',
    inputSchema: {
      trip_id: z.string().min(1),
      natural_input: z.string().optional(),
      title: z.string().optional(),
      paid_by: z.string().optional(),
      amount: z.number().positive().optional(),
      split_among: z.array(z.string()).optional(),
      category: z.string().optional(),
    },
  },
  {
    name: 'calculate_min_settlement',
    description: 'Run the Greedy Minimum-Cashflow Graph algorithm to compute minimum UPI transfers for a trip.',
    inputSchema: {
      trip_id: z.string().min(1),
    },
  },
  {
    name: 'replan_weather_conflict',
    description: 'Trigger RAG + weather disruption replanning to swap affected outdoor activities with indoor alternatives.',
    inputSchema: {
      trip_id: z.string().min(1),
      weather_condition: z.string().optional().describe('e.g. HEAVY_RAIN, STORM, LANDSLIDE'),
      day_number: z.number().int().positive().optional(),
    },
  },
  {
    name: 'update_packing_checklist',
    description: 'Toggle a packing checklist item or add a new packing item for a trip.',
    inputSchema: {
      trip_id: z.string().min(1),
      item_id: z.string().optional(),
      checked: z.boolean().optional(),
      add_item_name: z.string().optional(),
      add_item_category: z.string().optional(),
    },
  },
  {
    name: 'publish_scam_intel',
    description: 'Ingest a verified tourist scam alert, permit rule, or hidden gem from OpenClaw into the pgvector Scam RAG knowledge base.',
    inputSchema: {
      id: z.string().optional(),
      destination: z.string().min(2),
      title: z.string().min(3),
      type: z.enum(['SCAM_ALERT', 'HIDDEN_GEM', 'PERMIT_RULE']).default('SCAM_ALERT'),
      summary: z.string().min(5),
      action_advice: z.string().min(5),
      source_ref: z.string().default('openclaw/live-scam-intel'),
      tags: z.array(z.string()).default([]),
    },
  },
] as const;

export class McpService {
  private readonly db: DbClient;
  private readonly tripService: TripService;
  private readonly ragService?: RagService;

  constructor(db: DbClient, tripService: TripService, ragService?: RagService) {
    this.db = db;
    this.tripService = tripService;
    this.ragService = ragService;
  }

  private async logExecution(
    toolName: string,
    args: Record<string, unknown>,
    summary: string,
  ): Promise<void> {
    await this.db.execute(
      `INSERT INTO mcp_tool_logs (id, tool_name, arguments_json, result_summary, created_at)
       VALUES (?, ?, ?, ?, ?)`,
      [`mcp-${crypto.randomUUID().slice(0, 8)}`, toolName, JSON.stringify(args), summary, new Date().toISOString()],
    );
  }

  async listLogs(limit = 20) {
    return this.db.query<Record<string, unknown>>(
      'SELECT * FROM mcp_tool_logs ORDER BY created_at DESC LIMIT ?',
      [limit],
    );
  }

  async executeTool(name: string, args: Record<string, unknown>): Promise<Record<string, unknown>> {
    switch (name) {
      case 'get_trip_itinerary': {
        const parsed = z.object(MCP_TOOL_DEFINITIONS[0].inputSchema).parse(args);
        const trip = await this.tripService.getTripById(parsed.trip_id);
        if (!trip) throw new Error('TRIP_NOT_FOUND');
        await this.logExecution(name, args, `Returned ${trip.activities?.length ?? 0} activities for ${trip.id}`);
        return { trip };
      }
      case 'add_trip_expense': {
        const parsed = z.object(MCP_TOOL_DEFINITIONS[1].inputSchema).parse(args);
        const expense = await this.tripService.addExpense(parsed.trip_id, parsed);
        await this.logExecution(name, args, `Added expense ${expense.title} (₹${expense.amount})`);
        return { expense };
      }
      case 'calculate_min_settlement': {
        const parsed = z.object(MCP_TOOL_DEFINITIONS[2].inputSchema).parse(args);
        const settlement = await this.tripService.getSettlement(parsed.trip_id);
        await this.logExecution(name, args, `Computed ${settlement.transfers.length} min-cashflow transfers`);
        return { settlement };
      }
      case 'replan_weather_conflict': {
        const parsed = z.object(MCP_TOOL_DEFINITIONS[3].inputSchema).parse(args);
        const result = await this.tripService.replanForWeather(parsed.trip_id, {
          weather_condition: parsed.weather_condition,
          day_number: parsed.day_number,
        });
        await this.logExecution(
          name,
          args,
          `Swapped ${result.swapped_activities.length} outdoor activities for ${parsed.trip_id}`,
        );
        return result;
      }
      case 'update_packing_checklist': {
        const parsed = z.object(MCP_TOOL_DEFINITIONS[4].inputSchema).parse(args);
        const checklist = await this.tripService.updateChecklist(parsed.trip_id, {
          item_id: parsed.item_id,
          checked: parsed.checked,
          add_item: parsed.add_item_name
            ? { name: parsed.add_item_name, category: parsed.add_item_category }
            : undefined,
        });
        await this.logExecution(name, args, `Updated packing checklist (${checklist.length} items)`);
        return { checklist };
      }
      case 'publish_scam_intel': {
        if (!this.ragService) throw new Error('RAG_SERVICE_UNAVAILABLE');
        const parsed = z.object(MCP_TOOL_DEFINITIONS[5].inputSchema).parse(args);
        const guide = await this.ragService.addGuide(parsed);
        await this.logExecution(name, args, `Ingested ${guide.type} "${guide.title}" (${guide.destination}) into Vector RAG`);
        return { status: 'ingested', guide };
      }
      default:
        throw new Error(`UNKNOWN_MCP_TOOL:${name}`);
    }
  }
}
