import 'dotenv/config';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import type { ZodRawShape } from 'zod';
import { seedInitialData } from '../data/seedCatalog.ts';
import { openDatabaseClient } from '../db/client.ts';
import { initSchema } from '../db/schema.ts';
import { AuthService } from '../services/authService.ts';
import { MCP_TOOL_DEFINITIONS, McpService } from '../services/mcpService.ts';
import { RagService } from '../services/ragService.ts';
import { TripService } from '../services/tripService.ts';
import { WeatherService } from '../services/weatherService.ts';

export async function createTravoraMcpServer(options: { databaseUrl?: string; dbPath?: string } = {}) {
  const db = await openDatabaseClient({
    databaseUrl: options.databaseUrl ?? process.env.DATABASE_URL ?? '',
    dbPath: options.dbPath ?? process.env.DB_PATH ?? './data/travora.db',
  });
  await initSchema(db);

  const authService = new AuthService(db, process.env.JWT_SECRET ?? 'travora_dev_secret_change_in_prod');
  const ragService = new RagService(db);
  const weatherService = new WeatherService(false);
  const tripService = new TripService(db, ragService, weatherService);
  const mcpService = new McpService(db, tripService, ragService);

  await seedInitialData(db, authService, ragService);

  const server = new McpServer({
    name: 'travora-ai-mcp',
    version: '1.0.0',
  });

  for (const def of MCP_TOOL_DEFINITIONS) {
    server.tool(
      def.name,
      def.description,
      def.inputSchema as unknown as ZodRawShape,
      async (args: Record<string, unknown>) => {
        const result = await mcpService.executeTool(def.name, args);
        return {
          content: [
            {
              type: 'text' as const,
              text: JSON.stringify(result, null, 2),
            },
          ],
        };
      },
    );
  }

  return { server, db, mcpService };
}

const isEntrypoint = process.argv[1]?.endsWith('server.ts');
if (isEntrypoint) {
  const { server } = await createTravoraMcpServer();
  const transport = new StdioServerTransport();
  await server.connect(transport);
}
