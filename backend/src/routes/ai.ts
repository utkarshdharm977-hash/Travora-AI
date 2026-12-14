import { Router } from 'express';
import { z } from 'zod';
import type { RagService } from '../services/ragService.ts';
import type { WeatherService } from '../services/weatherService.ts';

const chatSchema = z.object({
  query: z.string().min(1),
  destination: z.string().optional(),
  app_context: z.string().optional(),
});

function cleanTopic(raw: string): string {
  return raw
    .trim()
    .replace(/[?!.]+$/, '')
    .replace(
      /^(?:please\s+|can you\s+|tell me\s+|explain\s+|what is the\s+|what is\s+|who is the\s+|who is\s+|where is\s+|when was\s+|why is\s+|how does\s+|define\s+)/i,
      '',
    )
    .replace(/\b(kya hai|kya hota hai|kaun hai|kahan hai|batao|samjhao)\b/gi, '')
    .replace(/\s+/g, ' ')
    .trim();
}

const GEMINI_MODELS = ['gemini-3.5-flash-lite', 'gemini-3.5-flash'] as const;

async function callGeminiChat(
  apiKey: string,
  systemPrompt: string,
  query: string,
): Promise<string | null> {
  for (const model of GEMINI_MODELS) {
    try {
      const resp = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          body: JSON.stringify({
            systemInstruction: { parts: [{ text: systemPrompt }] },
            contents: [{ role: 'user', parts: [{ text: query }] }],
            generationConfig: {
              temperature: 0.4,
              maxOutputTokens: 700,
            },
          }),
          signal: AbortSignal.timeout(12000),
        },
      );
      if (!resp.ok) {
        const errBody = await resp.text().catch(() => '');
        console.warn(`[Gemini AI] ${model} failed (${resp.status}): ${errBody.slice(0, 180)}`);
        continue;
      }
      const data = (await resp.json()) as {
        candidates?: Array<{ content?: { parts?: Array<{ text?: string }> } }>;
      };
      const text = data.candidates?.[0]?.content?.parts?.[0]?.text?.trim();
      if (text) return text;
    } catch (err) {
      console.warn(`[Gemini AI] ${model} error:`, err instanceof Error ? err.message : err);
      // Try next Gemini model or fallback provider cleanly.
    }
  }
  return null;
}

async function callOpenAiCompatibleChat(
  endpoint: string,
  apiKey: string,
  model: string,
  systemPrompt: string,
  query: string,
): Promise<string | null> {
  try {
    const resp = await fetch(endpoint, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${apiKey}`,
      },
      body: JSON.stringify({
        model,
        messages: [
          { role: 'system', content: systemPrompt },
          { role: 'user', content: query },
        ],
      }),
      signal: AbortSignal.timeout(5500),
    });
    if (!resp.ok) return null;
    const data = (await resp.json()) as {
      choices?: Array<{ message?: { content?: string } }>;
    };
    const text = data.choices?.[0]?.message?.content?.trim();
    return text || null;
  } catch {
    return null;
  }
}

export function createAiRouter(ragService: RagService, weatherService: WeatherService): Router {
  const router = Router();

  router.post('/chat', async (req, res, next) => {
    const parsed = chatSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    const { query, destination, app_context } = parsed.data;
    try {
      const geminiKey = process.env.GEMINI_API_KEY?.trim() ?? '';
      const groqKey = process.env.GROQ_API_KEY?.trim() ?? '';
      const openAiKey = process.env.OPENAI_API_KEY?.trim() ?? '';

      const systemPrompt = [
        'You are Travora Universal AI inside the Travora AI travel & companion app.',
        'Answer both app/trip questions (using the live app context) and any general-knowledge world questions accurately and concisely.',
        app_context ? `\nLIVE APP CONTEXT:\n${app_context}` : '',
      ].join('\n');

      if (geminiKey) {
        const text = await callGeminiChat(geminiKey, systemPrompt, query);
        if (text) {
          res.json({ answer: text, source: 'Backend Gemini AI' });
          return;
        }
      }

      if (groqKey) {
        const text = await callOpenAiCompatibleChat(
          'https://api.groq.com/openai/v1/chat/completions',
          groqKey,
          'llama-3.3-70b-versatile',
          systemPrompt,
          query,
        );
        if (text) {
          res.json({ answer: text, source: 'Backend Groq LLM' });
          return;
        }
      }

      if (openAiKey) {
        const text = await callOpenAiCompatibleChat(
          'https://api.openai.com/v1/chat/completions',
          openAiKey,
          'gpt-4o-mini',
          systemPrompt,
          query,
        );
        if (text) {
          res.json({ answer: text, source: 'Backend OpenAI' });
          return;
        }
      }

      // Check RAG guides if travel/scam/permit query
      if (/\b(scam|fraud|permit|insider|guide|gem|fare|taxi|scooter)\b/i.test(query)) {
        const ragHits = await ragService.search({ query, destination, limit: 3 });
        if (ragHits.length > 0) {
          const formatted = ragHits
            .map((g) => `• ${g.title} (${g.destination}): ${g.summary} — Action: ${g.action_advice}`)
            .join('\n');
          res.json({ answer: formatted, source: 'Backend RAG Vector KB' });
          return;
        }
      }

      // Check weather if weather query
      if (/\b(weather|rain|storm|forecast|mausam)\b/i.test(query) && destination) {
        const adv = await weatherService.probeAdvisory({ destination, weather_condition: 'AUTO' });
        res.json({
          answer: `Weather for ${adv.destination}: ${adv.advisory} (${adv.temperature_c}°C, Risk ${adv.risk_score}/100, Level: ${adv.risk_level})`,
          source: 'Backend Weather Probe',
        });
        return;
      }

      // General knowledge fallback via Wikipedia + DuckDuckGo
      const topic = cleanTopic(query) || query;
      const searchUrl = `https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(topic)}&srlimit=1&format=json`;
      const wikiSearch = await fetch(searchUrl, {
        headers: { 'User-Agent': 'TravoraAI/1.0 (support@travora.ai)' },
      });
      if (wikiSearch.ok) {
        const wJson = (await wikiSearch.json()) as {
          query?: { search?: Array<{ title?: string }> };
        };
        const title = wJson.query?.search?.[0]?.title;
        if (title) {
          const sumRes = await fetch(
            `https://en.wikipedia.org/api/rest_v1/page/summary/${encodeURIComponent(title.replace(/ /g, '_'))}`,
            { headers: { 'User-Agent': 'TravoraAI/1.0 (support@travora.ai)' } },
          );
          if (sumRes.ok) {
            const sumJson = (await sumRes.json()) as { extract?: string; description?: string };
            if (sumJson.extract) {
              res.json({
                answer: `${title}${sumJson.description ? ` (${sumJson.description})` : ''}\n${sumJson.extract}`,
                source: 'Backend Wikipedia Live',
              });
              return;
            }
          }
        }
      }

      res.json({ answer: '', source: 'none' });
    } catch (err) {
      next(err);
    }
  });

  return router;
}
