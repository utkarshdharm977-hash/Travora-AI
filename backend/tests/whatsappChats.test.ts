import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApp } from '../src/app.ts';

async function startTestServer() {
  const { app, db } = await createApp({
    databaseUrl: '',
    dbPath: ':memory:',
    jwtSecret: 'test-jwt-secret',
    enableLiveWeather: false,
  });

  const server = await new Promise<import('node:http').Server>((resolve) => {
    const s = app.listen(0, () => resolve(s));
  });
  const port = (server.address() as AddressInfo).port;
  const baseUrl = `http://127.0.0.1:${port}`;

  return {
    baseUrl,
    db,
    close: async () => {
      await new Promise<void>((resolve, reject) => {
        server.close((err) => (err ? reject(err) : resolve()));
      });
      await db.close();
    },
  };
}

test('POST /api/whatsapp/logs auto-links user identity, password hash, date & time', async () => {
  const srv = await startTestServer();
  try {
    const res = await fetch(`${srv.baseUrl}/api/whatsapp/logs`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        whatsapp_number: '8087412366',
        trip_id: 'TRIP-GOA-2026',
        destination: 'Goa, India',
        user_message: 'Bhai Candolim beach safety score kya hai?',
        ai_reply: 'Candolim beach safety score 96/100 hai. Evening 7 PM ke baad lifeguards off duty hote hain.',
      }),
    });
    assert.equal(res.status, 201);
    const body = (await res.json()) as { chat: Record<string, unknown> };
    assert.equal(body.chat.user_id, 'usr-utkarsh');
    assert.equal(body.chat.user_name, 'Utkarsh');
    assert.equal(body.chat.user_email, 'utkarsh@travora.ai');
    assert.equal(body.chat.whatsapp_number, '918087412366');
    assert.ok(String(body.chat.chat_date).match(/^\d{4}-\d{2}-\d{2}$/));
    assert.ok(String(body.chat.chat_time).length >= 6);

    const dbRow = await srv.db.queryOne<{ password_hash: string }>(
      'SELECT password_hash FROM whatsapp_ai_chats WHERE id = ?',
      [body.chat.id],
    );
    assert.ok(dbRow?.password_hash.includes(':'));
  } finally {
    await srv.close();
  }
});

test('POST /api/whatsapp/chat generates RAG/weather AI reply and stores turn in whatsapp_ai_chats', async () => {
  const srv = await startTestServer();
  try {
    const res = await fetch(`${srv.baseUrl}/api/whatsapp/chat`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        whatsapp_number: '919876543210',
        destination: 'Goa',
        user_message: 'Goa scooter rental scam tips batao',
      }),
    });
    assert.equal(res.status, 201);
    const body = (await res.json()) as { chat: Record<string, unknown> };
    assert.equal(body.chat.user_id, 'usr-rohan');
    assert.equal(body.chat.user_name, 'Rohan');
    assert.match(String(body.chat.ai_reply), /Scooter|360|deposit|scam/i);

    const listRes = await fetch(`${srv.baseUrl}/api/whatsapp/logs?whatsapp_number=9876543210`);
    assert.equal(listRes.status, 200);
    const listBody = (await listRes.json()) as { count: number; chats: Array<Record<string, unknown>> };
    assert.ok(listBody.count >= 2);
    assert.equal(listBody.chats[0].user_message, 'Goa scooter rental scam tips batao');
  } finally {
    await srv.close();
  }
});
