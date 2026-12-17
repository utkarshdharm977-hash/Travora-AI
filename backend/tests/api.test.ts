import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApp, type AppConfig } from '../src/app.ts';

async function startTestServer(overrides: AppConfig = {}) {
  const { app, db } = await createApp({
    databaseUrl: '',
    dbPath: ':memory:',
    jwtSecret: 'test-jwt-secret',
    enableLiveWeather: false,
    ...overrides,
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

async function jsonFetch(url: string, options: RequestInit = {}) {
  const res = await fetch(url, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(options.headers ?? {}),
    },
  });
  const body = (await res.json()) as Record<string, unknown>;
  return { status: res.status, body };
}

test('GET /health returns service readiness and MCP tool list', async () => {
  const srv = await startTestServer();
  try {
    const { status, body } = await jsonFetch(`${srv.baseUrl}/health`);
    assert.equal(status, 200);
    assert.equal(body.status, 'ok');
    assert.equal(body.service, 'travora-ai-backend');
    assert.ok(Number(body.rag_guides) >= 10);
    assert.equal((body.mcp_tools as string[]).length, 6);
    assert.ok((body.mcp_tools as string[]).includes('publish_scam_intel'));
  } finally {
    await srv.close();
  }
});

test('Auth register via Email OTP, login, /me and RBAC role enforcement work end-to-end', async () => {
  const sentEmails: Array<{ to: string; otp: string }> = [];
  const srv = await startTestServer({
    emailConfig: {
      sendHandler: async (payload) => {
        sentEmails.push({ to: payload.to, otp: payload.otp });
      },
    },
  });
  try {
    // Direct /register without OTP is blocked
    const directBlocked = await jsonFetch(`${srv.baseUrl}/api/auth/register`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Ananya',
        email: 'ananya@travora.ai',
        password: 'securepassword123',
        whatsapp_phone: '9876543211',
        role: 'Member',
      }),
    });
    assert.equal(directBlocked.status, 400);
    assert.equal(directBlocked.body.error, 'EMAIL_OTP_REQUIRED');

    // Request Email OTP for new Member (using a unique mobile number)
    const otpReq = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Ananya',
        email: 'ananya@travora.ai',
        password: 'securepassword123',
        whatsapp_phone: '9876543211',
        role: 'Member',
      }),
    });
    assert.equal(otpReq.status, 200);
    assert.equal(otpReq.body.status, 'OTP_SENT');
    assert.equal(otpReq.body.expires_in_seconds, 600);
    assert.equal(otpReq.body.max_attempts, 3);
    assert.equal(otpReq.body.lockout_seconds, 300);
    assert.equal(sentEmails.length, 1);
    assert.equal(sentEmails[0].to, 'ananya@travora.ai');

    const reg = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'ananya@travora.ai',
        otp: sentEmails[0].otp,
      }),
    });
    assert.equal(reg.status, 201);
    assert.ok(typeof reg.body.token === 'string');
    const memberUser = reg.body.user as Record<string, unknown>;
    assert.equal(memberUser.whatsapp_phone, '919876543211');
    assert.equal(memberUser.role, 'Member');
    assert.equal(memberUser.login_count, 0);
    assert.equal(memberUser.last_login_at, null);

    // Login as seeded Organizer
    const orgLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    assert.equal(orgLogin.status, 200);
    assert.equal((orgLogin.body.user as Record<string, unknown>).login_count, 1);
    assert.ok(typeof (orgLogin.body.user as Record<string, unknown>).last_login_at === 'string');
    const orgToken = orgLogin.body.token as string;

    // Login as seeded Guest
    const guestLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'guest@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    assert.equal(guestLogin.status, 200);
    const guestToken = guestLogin.body.token as string;

    // Guest can view trips
    const guestTrips = await jsonFetch(`${srv.baseUrl}/api/trips`, {
      headers: { Authorization: `Bearer ${guestToken}` },
    });
    assert.equal(guestTrips.status, 200);

    // Guest CANNOT create a trip (403)
    const guestCreate = await jsonFetch(`${srv.baseUrl}/api/trips`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${guestToken}` },
      body: JSON.stringify({ destination: 'Manali, Himachal', days: 3 }),
    });
    assert.equal(guestCreate.status, 403);

    // Member CANNOT trigger Organizer-only replan (403)
    const memberToken = reg.body.token as string;
    const memberReplan = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/replan`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${memberToken}` },
      body: JSON.stringify({ weather_condition: 'HEAVY_RAIN' }),
    });
    assert.equal(memberReplan.status, 403);

    // Verify 4-char PIN registration via OTP + phone-number login (used by Flutter AuthScreen)
    const pinOtpReq = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Kabir',
        email: 'kabir@travora.ai',
        password: '1234',
        whatsapp_phone: '7777788888',
        role: 'Member',
      }),
    });
    assert.equal(pinOtpReq.status, 200);
    const pinReg = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'kabir@travora.ai',
        otp: sentEmails[1].otp,
      }),
    });
    assert.equal(pinReg.status, 201);

    const phoneLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        whatsapp_phone: '7777788888',
        password: '1234',
      }),
    });
    assert.equal(phoneLogin.status, 200);
    assert.equal((phoneLogin.body.user as Record<string, unknown>).name, 'Kabir');
    assert.equal((phoneLogin.body.user as Record<string, unknown>).login_count, 1);

    const phoneLoginWithCountry = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        whatsapp_phone: '+91 7777788888',
        password: '1234',
      }),
    });
    assert.equal(phoneLoginWithCountry.status, 200);
    assert.equal((phoneLoginWithCountry.body.user as Record<string, unknown>).name, 'Kabir');

    // Verify /me for Organizer
    const me = await jsonFetch(`${srv.baseUrl}/api/auth/me`, {
      headers: { Authorization: `Bearer ${orgToken}` },
    });
    assert.equal(me.status, 200);
    assert.equal((me.body.user as Record<string, unknown>).role, 'Organizer');
  } finally {
    await srv.close();
  }
});

test('Trip prompt creation, natural expense logging, and settlement calculation', async () => {
  const srv = await startTestServer();
  try {
    const login = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    const token = login.body.token as string;

    // Create trip via natural prompt
    const created = await jsonFetch(`${srv.baseUrl}/api/trips`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        prompt: 'Plan 4 days Manali adventure under 28000',
        members: ['Utkarsh', 'Rohan', 'Aman'],
      }),
    });
    assert.equal(created.status, 201);
    const trip = created.body.trip as Record<string, unknown>;
    assert.equal(trip.destination, 'Manali, Himachal');
    assert.equal(trip.total_budget, 28000);
    const tripId = trip.id as string;

    // Add natural language expense
    const expRes = await jsonFetch(`${srv.baseUrl}/api/trips/${tripId}/expenses`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        natural_input: 'Cab 1500 paid by Rohan',
      }),
    });
    assert.equal(expRes.status, 201);
    const expense = expRes.body.expense as Record<string, unknown>;
    assert.equal(expense.paid_by, 'Rohan');
    assert.equal(expense.amount, 1500);

    // Settlement should produce 2 transfers of ₹500 each to Rohan
    const settle = await jsonFetch(`${srv.baseUrl}/api/trips/${tripId}/settlement`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(settle.status, 200);
    const transfers = settle.body.transfers as Array<Record<string, unknown>>;
    assert.equal(transfers.length, 2);
    assert.ok(transfers.every((t) => t.to === 'Rohan' && t.amount === 500));
  } finally {
    await srv.close();
  }
});

test('Weather disruption replan swaps outdoor spots to indoor and updates checklist', async () => {
  const srv = await startTestServer();
  try {
    const login = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    const token = login.body.token as string;

    const replan = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/replan`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({ weather_condition: 'STORM', day_number: 2 }),
    });
    assert.equal(replan.status, 200);
    const swapped = replan.body.swapped_activities as Array<Record<string, unknown>>;
    assert.ok(swapped.length >= 1);
    assert.equal(swapped[0].is_outdoor, false);
    assert.equal(swapped[0].is_swapped_for_weather, true);
    assert.ok(typeof swapped[0].original_title === 'string');

    // Checklist should include weather-triggered poncho item
    const checklist = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/checklist`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(checklist.status, 200);
    const items = checklist.body.checklist as Array<Record<string, unknown>>;
    assert.ok(items.some((i) => i.weather_triggered === true));

    // Toggle first checklist item
    const firstId = items[0].id as string;
    const prevChecked = Boolean(items[0].checked);
    const toggled = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/checklist`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({ item_id: firstId, checked: !prevChecked }),
    });
    assert.equal(toggled.status, 200);
    const updatedItems = toggled.body.checklist as Array<Record<string, unknown>>;
    const updatedFirst = updatedItems.find((i) => i.id === firstId);
    assert.equal(updatedFirst?.checked, !prevChecked);
  } finally {
    await srv.close();
  }
});

test('RAG insider-search returns relevant scam alerts and supports adding new guides', async () => {
  const srv = await startTestServer();
  try {
    const login = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    const token = login.body.token as string;

    const searchRes = await jsonFetch(
      `${srv.baseUrl}/api/rag/insider-search?q=scooter+deposit+scam&destination=Goa`,
      { headers: { Authorization: `Bearer ${token}` } },
    );
    assert.equal(searchRes.status, 200);
    const results = searchRes.body.results as Array<Record<string, unknown>>;
    assert.ok(results.length >= 1);
    assert.equal(results[0].id, 'rag-1');
    assert.ok(Number(results[0].similarity_score) > 0.3);

    const addRes = await jsonFetch(`${srv.baseUrl}/api/rag/guides`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        destination: 'Goa',
        title: 'Anjuna Flea Market Bargaining Tip',
        type: 'HIDDEN_GEM',
        summary: 'Vendors quote 2x tourist pricing before 5 PM.',
        action_advice: 'Compare 3 stalls and pay via UPI only after inspecting.',
        tags: ['goa', 'shopping', 'market'],
      }),
    });
    assert.equal(addRes.status, 201);
  } finally {
    await srv.close();
  }
});

test('n8n webhook, OpenClaw weather advisory, triage-replan, and all 5 MCP tools work', async () => {
  const srv = await startTestServer();
  try {
    const login = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    const token = login.body.token as string;

    // 1. OpenClaw probe
    const probe = await jsonFetch(`${srv.baseUrl}/api/openclaw/weather-advisory`, {
      method: 'POST',
      body: JSON.stringify({
        destination: 'Manali, Himachal',
        day_number: 2,
        weather_condition: 'LANDSLIDE',
      }),
    });
    assert.equal(probe.status, 200);
    assert.equal(probe.body.risk_level, 'CRITICAL');
    assert.equal(probe.body.requires_replan, true);

    // 2. n8n triage-replan
    const triage = await jsonFetch(`${srv.baseUrl}/api/trips/triage-replan`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        destination: 'Goa, India',
        weather_condition: 'HEAVY_RAIN',
        day_number: 1,
      }),
    });
    assert.equal(triage.status, 200);
    assert.equal(triage.body.status, 'replanned');

    // 3. n8n webhook alert
    const hook = await jsonFetch(`${srv.baseUrl}/api/webhooks/n8n-alert`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        event_type: 'SAFE_CHECKIN_SOS',
        destination: 'Goa, India',
        triggered_by: 'Utkarsh',
      }),
    });
    assert.equal(hook.status, 200);
    assert.equal(hook.body.status, 'received');

    // 4. List MCP tools
    const toolsRes = await jsonFetch(`${srv.baseUrl}/api/mcp/tools`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(toolsRes.status, 200);
    assert.equal(toolsRes.body.count, 6);

    // 4b. OpenClaw scam-ingest endpoint + publish_scam_intel MCP tool
    const ingestRes = await jsonFetch(`${srv.baseUrl}/api/openclaw/scam-ingest`, {
      method: 'POST',
      body: JSON.stringify({
        source_agent: 'OpenClaw',
        items: [
          {
            id: 'openclaw-goa-villa-1',
            destination: 'Goa',
            title: 'Fake Beach Villa Advance UPI Trap',
            type: 'SCAM_ALERT',
            summary: 'Instagram clones ask for 50% advance via personal UPI handle.',
            action_advice: 'Verify GST bill and official property landline before paying.',
            source_ref: 'openclaw/live-scam-intel',
            tags: ['goa', 'villa', 'upi'],
          },
        ],
      }),
    });
    assert.equal(ingestRes.status, 201);
    assert.equal(ingestRes.body.count, 1);

    const mcpPublish = await jsonFetch(`${srv.baseUrl}/api/mcp/execute`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        tool: 'publish_scam_intel',
        arguments: {
          id: 'openclaw-mcp-ujjain-1',
          destination: 'Ujjain',
          title: 'Fake VIP Bhasma Aarti WhatsApp PDF',
          type: 'SCAM_ALERT',
          summary: 'Touts send forged QR slips for ₹2,500.',
          action_advice: 'Book strictly on shrimahakaleshwar.com.',
          tags: ['ujjain', 'bhasma', 'qr'],
        },
      }),
    });
    assert.equal(mcpPublish.status, 200);

    // 5. Execute MCP tools
    const mcpGet = await jsonFetch(`${srv.baseUrl}/api/mcp/execute`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        tool: 'get_trip_itinerary',
        arguments: { trip_id: 'TRIP-GOA-2026' },
      }),
    });
    assert.equal(mcpGet.status, 200);

    const mcpExp = await jsonFetch(`${srv.baseUrl}/api/mcp/execute`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        tool: 'add_trip_expense',
        arguments: { trip_id: 'TRIP-GOA-2026', natural_input: 'Coffee 400 paid by Aman' },
      }),
    });
    assert.equal(mcpExp.status, 200);

    const mcpSettle = await jsonFetch(`${srv.baseUrl}/api/mcp/execute`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        tool: 'calculate_min_settlement',
        arguments: { trip_id: 'TRIP-GOA-2026' },
      }),
    });
    assert.equal(mcpSettle.status, 200);

    const mcpPack = await jsonFetch(`${srv.baseUrl}/api/mcp/execute`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        tool: 'update_packing_checklist',
        arguments: { trip_id: 'TRIP-GOA-2026', add_item_name: 'Portable Torch' },
      }),
    });
    assert.equal(mcpPack.status, 200);

    const mcpReplan = await jsonFetch(`${srv.baseUrl}/api/mcp/execute`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        tool: 'replan_weather_conflict',
        arguments: { trip_id: 'TRIP-GOA-2026', weather_condition: 'STORM' },
      }),
    });
    assert.equal(mcpReplan.status, 200);
  } finally {
    await srv.close();
  }
});

test('Bookings CRUD, custom expense shares, activity delete, trip update, and profile update persist cleanly', async () => {
  const srv = await startTestServer();
  try {
    const login = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    const token = login.body.token as string;

    // 1. Update user profile via PATCH /api/auth/me
    const profileRes = await jsonFetch(`${srv.baseUrl}/api/auth/me`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        whatsapp_phone: '9876501234',
        whatsapp_alerts_enabled: false,
      }),
    });
    assert.equal(profileRes.status, 200);
    const updatedUser = profileRes.body.user as Record<string, unknown>;
    assert.equal(updatedUser.whatsapp_phone, '919876501234');
    assert.equal(updatedUser.whatsapp_alerts_enabled, false);

    // 2. Seeded trip should include default bookings
    const bookingsGet = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/bookings`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(bookingsGet.status, 200);
    assert.ok((bookingsGet.body.bookings as Array<unknown>).length >= 3);

    // 3. Add, update, and delete a flight booking
    const bookingCreate = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/bookings`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        type: 'flight',
        title: 'IndiGo 6E-422',
        provider: 'IndiGo',
        pnr_or_ref: '6E8K9P',
        status: 'Confirmed',
        date_label: '12 Dec 2026',
        origin_code: 'NAG',
        origin_city: 'Nagpur',
        dest_code: 'GOI',
        dest_city: 'Goa',
        seat_or_room: '14A',
        price_inr: 5200,
        is_user_added: true,
      }),
    });
    assert.equal(bookingCreate.status, 201);
    const bookingId = (bookingCreate.body.booking as Record<string, unknown>).id as string;

    const bookingPatch = await jsonFetch(
      `${srv.baseUrl}/api/trips/TRIP-GOA-2026/bookings/${bookingId}`,
      {
        method: 'PATCH',
        headers: { Authorization: `Bearer ${token}` },
        body: JSON.stringify({ seat_or_room: '12C', status: 'Boarded' }),
      },
    );
    assert.equal(bookingPatch.status, 200);
    assert.equal((bookingPatch.body.booking as Record<string, unknown>).seat_or_room, '12C');

    const bookingDel = await jsonFetch(
      `${srv.baseUrl}/api/trips/TRIP-GOA-2026/bookings/${bookingId}`,
      {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${token}` },
      },
    );
    assert.equal(bookingDel.status, 200);

    // 4. Custom shares expense + patch + delete
    const customExp = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/expenses`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        title: 'Villa Extra Bed',
        paid_by: 'Utkarsh',
        amount: 3000,
        split_among: ['Utkarsh', 'Rohan'],
        custom_shares: { Utkarsh: 1000, Rohan: 2000 },
        category: 'Stay',
      }),
    });
    assert.equal(customExp.status, 201);
    const expId = (customExp.body.expense as Record<string, unknown>).id as string;

    const expPatch = await jsonFetch(
      `${srv.baseUrl}/api/trips/TRIP-GOA-2026/expenses/${expId}`,
      {
        method: 'PATCH',
        headers: { Authorization: `Bearer ${token}` },
        body: JSON.stringify({ amount: 3200 }),
      },
    );
    assert.equal(expPatch.status, 200);
    assert.equal((expPatch.body.expense as Record<string, unknown>).amount, 3200);

    const expDel = await jsonFetch(
      `${srv.baseUrl}/api/trips/TRIP-GOA-2026/expenses/${expId}`,
      {
        method: 'DELETE',
        headers: { Authorization: `Bearer ${token}` },
      },
    );
    assert.equal(expDel.status, 200);

    // 5. Update trip members & delete an activity
    const tripPatch = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({ members: ['Utkarsh', 'Rohan', 'Aman', 'Priya', 'Kabir'] }),
    });
    assert.equal(tripPatch.status, 200);
    assert.equal(((tripPatch.body.trip as Record<string, unknown>).members as string[]).length, 5);

    const actDel = await jsonFetch(`${srv.baseUrl}/api/trips/TRIP-GOA-2026/activities/goa-1`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(actDel.status, 200);
  } finally {
    await srv.close();
  }
});

test('Email OTP enforces mandatory unique mobile number (1 number = 1 account), 3 wrong attempts lockout (5 min), and 10 min expiry', async () => {
  let fakeNow = Date.parse('2026-12-13T10:00:00.000Z');
  const sentEmails: Array<{ to: string; otp: string }> = [];
  const srv = await startTestServer({
    nowFn: () => fakeNow,
    emailConfig: {
      sendHandler: async (payload) => {
        sentEmails.push({ to: payload.to, otp: payload.otp });
      },
    },
  });

  try {
    // 1. Missing or invalid mobile number is rejected
    const missingPhone = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Neha',
        email: 'neha@travora.ai',
        password: 'password123',
        whatsapp_phone: '12345',
      }),
    });
    assert.equal(missingPhone.status, 400);

    // 2. Trying to register a new email with an already registered phone (seeded Utkarsh: 918087412366) is rejected
    const duplicatePhone = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Duplicate User',
        email: 'second.email@travora.ai',
        password: 'password123',
        whatsapp_phone: '8087412366',
      }),
    });
    assert.equal(duplicatePhone.status, 409);
    assert.equal(duplicatePhone.body.error, 'PHONE_ALREADY_EXISTS');

    // 3. Valid request sends OTP with 10 min expiry
    const req1 = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Meera',
        email: 'meera@travora.ai',
        password: 'password123',
        whatsapp_phone: '9988776655',
      }),
    });
    assert.equal(req1.status, 200);
    assert.equal(sentEmails.length, 1);
    const firstOtp = sentEmails[0].otp;
    const wrongOtp = firstOtp === '000000' ? '111111' : '000000';

    // 4. 2 wrong attempts decrement remaining attempts; 3rd locks for 5 minutes
    const wrong1 = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'meera@travora.ai', otp: wrongOtp }),
    });
    assert.equal(wrong1.status, 400);
    assert.equal(wrong1.body.error, 'INVALID_OTP');
    assert.equal(wrong1.body.attempts_remaining, 2);

    const wrong2 = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'meera@travora.ai', otp: wrongOtp }),
    });
    assert.equal(wrong2.status, 400);
    assert.equal(wrong2.body.error, 'INVALID_OTP');
    assert.equal(wrong2.body.attempts_remaining, 1);

    const wrong3 = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'meera@travora.ai', otp: wrongOtp }),
    });
    assert.equal(wrong3.status, 429);
    assert.equal(wrong3.body.error, 'OTP_LOCKED');
    assert.equal(wrong3.body.attempts_remaining, 0);
    assert.equal(wrong3.body.retry_after_seconds, 300);

    // 5. During 5 min lockout, even the previously valid OTP or requesting a new OTP is blocked
    fakeNow += 2 * 60 * 1000;
    const blockedVerify = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'meera@travora.ai', otp: firstOtp }),
    });
    assert.equal(blockedVerify.status, 429);
    assert.equal(blockedVerify.body.error, 'OTP_LOCKED');

    const blockedReq = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Meera',
        email: 'meera@travora.ai',
        password: 'password123',
        whatsapp_phone: '9988776655',
      }),
    });
    assert.equal(blockedReq.status, 429);
    assert.equal(blockedReq.body.error, 'OTP_LOCKED');

    // 6. After 5 minutes pass, requesting a fresh OTP succeeds
    fakeNow += 3 * 60 * 1000 + 1000;
    const req2 = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Meera',
        email: 'meera@travora.ai',
        password: 'password123',
        whatsapp_phone: '9988776655',
      }),
    });
    assert.equal(req2.status, 200);
    assert.equal(sentEmails.length, 2);
    const secondOtp = sentEmails[1].otp;

    // 7. After 10 minutes pass, OTP expires (410 OTP_EXPIRED)
    fakeNow += 10 * 60 * 1000 + 1000;
    const expiredVerify = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'meera@travora.ai', otp: secondOtp }),
    });
    assert.equal(expiredVerify.status, 410);
    assert.equal(expiredVerify.body.error, 'OTP_EXPIRED');

    // 8. Request OTP again and verify within window -> creates account
    const req3 = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Meera',
        email: 'meera@travora.ai',
        password: 'password123',
        whatsapp_phone: '9988776655',
      }),
    });
    assert.equal(req3.status, 200);
    const thirdOtp = sentEmails[2].otp;

    const okVerify = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'meera@travora.ai', otp: thirdOtp }),
    });
    assert.equal(okVerify.status, 201);
    const meeraToken = okVerify.body.token as string;
    assert.equal((okVerify.body.user as Record<string, unknown>).whatsapp_phone, '919988776655');

    // 9. Another user cannot update their profile phone to Meera's phone
    const orgLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({ email: 'utkarsh@travora.ai', password: 'travora-demo-pass' }),
    });
    const orgToken = orgLogin.body.token as string;
    const hijackPhone = await jsonFetch(`${srv.baseUrl}/api/auth/me`, {
      method: 'PATCH',
      headers: { Authorization: `Bearer ${orgToken}` },
      body: JSON.stringify({ whatsapp_phone: '9988776655' }),
    });
    assert.equal(hijackPhone.status, 409);
    assert.equal(hijackPhone.body.error, 'PHONE_ALREADY_EXISTS');

    // 10. Second email trying to register with Meera's number is blocked
    const secondEmailSamePhone = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Meera Alt',
        email: 'meera.alt@travora.ai',
        password: 'password123',
        whatsapp_phone: '9988776655',
      }),
    });
    assert.equal(secondEmailSamePhone.status, 409);
    assert.equal(secondEmailSamePhone.body.error, 'PHONE_ALREADY_EXISTS');
    assert.ok(meeraToken.length > 0);
  } finally {
    await srv.close();
  }
});

test('POST /api/trips/join connects a friend by trip_id or join_code and syncs bookings & expenses', async () => {
  const srv = await startTestServer();
  try {
    const orgLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({ email: 'utkarsh@travora.ai', password: 'travora-demo-pass' }),
    });
    const token = orgLogin.body.token as string;

    const created = await jsonFetch(`${srv.baseUrl}/api/trips`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        destination: 'Manali, Himachal',
        days: 3,
        total_budget: 18000,
        members: ['Utkarsh', 'Rohan'],
      }),
    });
    assert.equal(created.status, 201);
    const tripId = (created.body.trip as Record<string, unknown>).id as string;

    await jsonFetch(`${srv.baseUrl}/api/trips/${tripId}/expenses`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        title: 'Volvo Bus Tickets',
        paid_by: 'Utkarsh',
        amount: 2400,
        split_among: ['Utkarsh', 'Rohan'],
      }),
    });

    await jsonFetch(`${srv.baseUrl}/api/trips/${tripId}/bookings`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({
        type: 'bus',
        title: 'HRTC Volvo AC',
        provider: 'HRTC',
        pnr_or_ref: 'HRTC-9981',
        status: 'Confirmed',
        date_label: 'Dec 20',
        price_inr: 2400,
      }),
    });

    const joined = await jsonFetch(`${srv.baseUrl}/api/trips/join`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({ trip_id: tripId, member_name: 'Kunal' }),
    });
    assert.equal(joined.status, 200);
    const syncedTrip = joined.body.trip as Record<string, unknown>;
    const members = syncedTrip.members as string[];
    assert.ok(members.includes('Kunal'));
    const bookings = syncedTrip.bookings as Array<Record<string, unknown>>;
    assert.ok(bookings.some((b) => b.title === 'HRTC Volvo AC'));
    assert.equal((syncedTrip.expenses as unknown[]).length, 1);
    assert.ok(typeof joined.body.join_code === 'string');

    // Join via generated join_code also works
    const joinedByCode = await jsonFetch(`${srv.baseUrl}/api/trips/join`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: JSON.stringify({ join_code: joined.body.join_code, member_name: 'Neha' }),
    });
    assert.equal(joinedByCode.status, 200);
    const updatedMembers = (joinedByCode.body.trip as Record<string, unknown>).members as string[];
    assert.ok(updatedMembers.includes('Neha'));
  } finally {
    await srv.close();
  }
});

test('Forgot Password OTP flow validates email, enforces 3-attempt lockout, resets password, and updates login', async () => {
  let fakeNow = Date.parse('2026-12-13T12:00:00.000Z');
  const sentEmails: Array<{ to: string; otp: string }> = [];
  const srv = await startTestServer({
    nowFn: () => fakeNow,
    emailConfig: {
      sendHandler: async (payload) => {
        sentEmails.push({ to: payload.to, otp: payload.otp });
      },
    },
  });

  try {
    // 1. Unknown email rejected cleanly
    const unknownReq = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/request-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'nobody@travora.ai' }),
    });
    assert.equal(unknownReq.status, 404);
    assert.equal(unknownReq.body.error, 'EMAIL_NOT_FOUND');

    // 2. Seeded organizer requests password reset OTP
    const otpReq = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/request-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'utkarsh@travora.ai' }),
    });
    assert.equal(otpReq.status, 200);
    assert.equal(sentEmails.length, 1);
    assert.equal(sentEmails[0].to, 'utkarsh@travora.ai');

    const firstOtp = sentEmails[0].otp;
    const wrongOtp = firstOtp === '000000' ? '111111' : '000000';

    // 3. 3 wrong OTPs lock out verification for 5 minutes
    for (let i = 1; i <= 2; i += 1) {
      const wrongTry = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/reset`, {
        method: 'POST',
        body: JSON.stringify({
          email: 'utkarsh@travora.ai',
          otp: wrongOtp,
          new_password: 'new-secret-pass',
        }),
      });
      assert.equal(wrongTry.status, 400);
      assert.equal(wrongTry.body.error, 'INVALID_OTP');
      assert.equal(wrongTry.body.attempts_remaining, 3 - i);
    }

    const wrong3 = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/reset`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        otp: wrongOtp,
        new_password: 'new-secret-pass',
      }),
    });
    assert.equal(wrong3.status, 429);
    assert.equal(wrong3.body.error, 'OTP_LOCKED');

    // 4. After 5 min lockout expires, request fresh OTP and reset password
    fakeNow += 5 * 60 * 1000 + 1000;
    const otpReq2 = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/request-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'utkarsh@travora.ai' }),
    });
    assert.equal(otpReq2.status, 200);
    assert.equal(sentEmails.length, 2);

    const resetRes = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/reset`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        otp: sentEmails[1].otp,
        new_password: 'new-secret-pass',
      }),
    });
    assert.equal(resetRes.status, 200);
    assert.equal(resetRes.body.status, 'PASSWORD_RESET');

    // 5. Old password fails, new password succeeds
    const oldLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({ email: 'utkarsh@travora.ai', password: 'travora-demo-pass' }),
    });
    assert.equal(oldLogin.status, 401);

    const newLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({ email: 'utkarsh@travora.ai', password: 'new-secret-pass' }),
    });
    assert.equal(newLogin.status, 200);
    assert.ok(typeof newLogin.body.token === 'string' && newLogin.body.token.length > 0);
  } finally {
    await srv.close();
  }
});

test('Orphaned user_registrations without user_logins can recover via Forgot Password and log in by phone or email', async () => {
  const sentEmails: Array<{ to: string; otp: string }> = [];
  const srv = await startTestServer({
    emailConfig: {
      sendHandler: async (payload) => {
        const otpMatch = payload.text.match(/\b(\d{6})\b/);
        sentEmails.push({ to: payload.to, otp: otpMatch?.[1] ?? '' });
      },
    },
  });

  try {
    // Simulate legacy/orphaned user in user_registrations without user_logins
    await srv.db.execute(
      `INSERT INTO user_registrations (id, name, email, whatsapp_phone, role, upi_handle, whatsapp_alerts_enabled, registered_at)
       VALUES (?, ?, ?, ?, ?, ?, 1, ?)`,
      ['usr-orphan-1', 'Utkarsh', 'orphan.user@gmail.com', '919229487187', 'Organizer', 'utkarsh@okaxis', '2026-12-13T15:20:40.505Z'],
    );

    const failLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({ whatsapp_phone: '9229487187', password: 'any-password' }),
    });
    assert.equal(failLogin.status, 401);
    assert.equal(failLogin.body.error, 'PASSWORD_RESET_REQUIRED');
    assert.ok(String(failLogin.body.message).includes('orphan.user@gmail.com'));

    // Request Forgot Password OTP for orphaned user
    const otpReq = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/request-otp`, {
      method: 'POST',
      body: JSON.stringify({ email: 'Orphan.User@Gmail.com' }),
    });
    assert.equal(otpReq.status, 200);
    assert.equal(sentEmails.length, 1);

    // Reset password -> creates user_logins row
    const resetRes = await jsonFetch(`${srv.baseUrl}/api/auth/forgot-password/reset`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'orphan.user@gmail.com',
        otp: sentEmails[0].otp,
        new_password: 'recovered-pass-99',
      }),
    });
    assert.equal(resetRes.status, 200);

    // Login by 10-digit phone, 0-prefixed phone, and mixed-case email all succeed
    for (const payload of [
      { whatsapp_phone: '9229487187', password: 'recovered-pass-99' },
      { whatsapp_phone: '09229487187', password: 'recovered-pass-99' },
      { email: 'Orphan.User@Gmail.com', password: 'recovered-pass-99' },
    ]) {
      const okLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
        method: 'POST',
        body: JSON.stringify(payload),
      });
      assert.equal(okLogin.status, 200);
      assert.equal((okLogin.body.user as Record<string, unknown>).id, 'usr-orphan-1');
    }
  } finally {
    await srv.close();
  }
});

test('EmailService delivers via Brevo HTTPS API when BREVO_API_KEY is set and returns 502 OTP_DELIVERY_FAILED on provider error', async () => {
  const apiCalls: Array<{ url: string; apiKey: string | null }> = [];
  const okSrv = await startTestServer({
    emailConfig: {
      brevoApiKey: 'xkeysib-test-key',
      smtpFrom: 'Travora AI <travoraai@gmail.com>',
      fetchImpl: async (input, init) => {
        const headers = new Headers(init?.headers);
        apiCalls.push({ url: String(input), apiKey: headers.get('api-key') });
        return new Response(JSON.stringify({ messageId: '<msg-1>' }), { status: 201 });
      },
    },
  });
  try {
    const health = await jsonFetch(`${okSrv.baseUrl}/health`);
    assert.equal(health.body.email_otp_channel, 'BREVO_API');

    const otpReq = await jsonFetch(`${okSrv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Brevo User',
        email: 'brevo.user@travora.ai',
        password: 'password123',
        whatsapp_phone: '9876543299',
      }),
    });
    assert.equal(otpReq.status, 200);
    assert.equal(otpReq.body.delivery_channel, 'BREVO_API');
    assert.equal(apiCalls.length, 1);
    assert.equal(apiCalls[0].url, 'https://api.brevo.com/v3/smtp/email');
    assert.equal(apiCalls[0].apiKey, 'xkeysib-test-key');
  } finally {
    await okSrv.close();
  }

  const failSrv = await startTestServer({
    emailConfig: {
      sendHandler: async () => {
        throw new Error('Connection timeout');
      },
    },
  });
  try {
    const failReq = await jsonFetch(`${failSrv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Fail User',
        email: 'fail.user@travora.ai',
        password: 'password123',
        whatsapp_phone: '9876543288',
      }),
    });
    assert.equal(failReq.status, 502);
    assert.equal(failReq.body.error, 'OTP_DELIVERY_FAILED');
  } finally {
    await failSrv.close();
  }
});
