import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import test from 'node:test';
import { createApp } from '../src/app.ts';
import type { TwilioVoiceConfig } from '../src/services/voiceCallService.ts';

async function startVoiceTestServer(options: {
  twilioConfig?: TwilioVoiceConfig;
  fetchImpl?: typeof fetch;
} = {}) {
  const { app, db } = await createApp({
    databaseUrl: '',
    dbPath: ':memory:',
    jwtSecret: 'test-jwt-secret',
    enableLiveWeather: false,
    twilioConfig: options.twilioConfig,
    fetchImpl: options.fetchImpl,
  });

  const server = await new Promise<import('node:http').Server>((resolve) => {
    const s = app.listen(0, () => resolve(s));
  });
  const port = (server.address() as AddressInfo).port;
  const baseUrl = `http://127.0.0.1:${port}`;

  return {
    baseUrl,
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

test('Hybrid trigger auto-falls back to INTERNET_CALL when Twilio is not configured', async () => {
  const srv = await startVoiceTestServer({
    twilioConfig: { accountSid: '', authToken: '', fromNumber: '', publicBaseUrl: '' },
  });
  try {
    const { status, body } = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_name: 'Utkarsh',
        phone_number: '9876543210',
        call_purpose: 'WEATHER_ALERT',
        preferred_channel: 'HYBRID_SIM_FIRST',
      }),
    });

    assert.equal(status, 201);
    assert.equal(body.channel_used, 'INTERNET_CALL');
    assert.equal(body.fallback_triggered, true);
    assert.equal(body.fallback_reason, 'TWILIO_CREDENTIALS_NOT_CONFIGURED');

    const call = body.call as Record<string, unknown>;
    assert.equal(call.status, 'RINGING_IN_APP');
    assert.equal(call.phone_number, '+919876543210');

    const pending = await jsonFetch(`${srv.baseUrl}/api/calls/pending`);
    assert.equal(pending.status, 200);
    assert.equal(pending.body.count, 1);
  } finally {
    await srv.close();
  }
});

test('Hybrid trigger auto-falls back to INTERNET_CALL when Twilio hits trial limit or unverified error', async () => {
  const mockFetch: typeof fetch = async () =>
    new Response(
      JSON.stringify({ code: 21219, message: 'The number is unverified in trial.' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );

  const srv = await startVoiceTestServer({
    twilioConfig: {
      accountSid: 'AC_TEST',
      authToken: 'TOKEN_TEST',
      fromNumber: '+15005550006',
      publicBaseUrl: 'https://demo.ngrok.io',
    },
    fetchImpl: mockFetch,
  });

  try {
    const { status, body } = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_name: 'Rohan',
        phone_number: '9123456789',
        call_purpose: 'SAFE_CHECKIN',
        preferred_channel: 'HYBRID_SIM_FIRST',
      }),
    });

    assert.equal(status, 201);
    assert.equal(body.channel_used, 'INTERNET_CALL');
    assert.equal(body.fallback_triggered, true);
    assert.equal(body.fallback_reason, 'SIM_TRIAL_UNVERIFIED_NUMBER');
  } finally {
    await srv.close();
  }
});

test('SIM call switches automatically to INTERNET_CALL when Twilio reports no-answer', async () => {
  const mockFetch: typeof fetch = async () =>
    new Response(
      JSON.stringify({ sid: 'CA_SIM_12345', status: 'queued' }),
      { status: 201, headers: { 'Content-Type': 'application/json' } },
    );

  const srv = await startVoiceTestServer({
    twilioConfig: {
      accountSid: 'AC_TEST',
      authToken: 'TOKEN_TEST',
      fromNumber: '+15005550006',
      publicBaseUrl: 'https://demo.ngrok.io',
    },
    fetchImpl: mockFetch,
  });

  try {
    const trigger = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_name: 'Utkarsh',
        phone_number: '9876543210',
        call_purpose: 'WEATHER_ALERT',
      }),
    });

    assert.equal(trigger.status, 201);
    assert.equal(trigger.body.channel_used, 'SIM');
    assert.equal(trigger.body.fallback_triggered, false);

    const callId = (trigger.body.call as Record<string, unknown>).id as string;

    // Simulate Twilio webhook reporting SIM no-answer
    const statusRes = await fetch(`${srv.baseUrl}/api/calls/twilio-status/${callId}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ CallStatus: 'no-answer' }).toString(),
    });
    assert.equal(statusRes.status, 200);
    const statusBody = (await statusRes.json()) as { call: Record<string, unknown> };
    assert.equal(statusBody.call.active_channel, 'INTERNET_CALL');
    assert.equal(statusBody.call.status, 'RINGING_IN_APP');
    assert.equal(statusBody.call.fallback_triggered, true);
    assert.equal(statusBody.call.fallback_reason, 'SIM_NO_ANSWER');

    // TwiML opening & speech turn should return valid XML and execute weather replan
    const twimlStart = await fetch(`${srv.baseUrl}/api/calls/twiml/${callId}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: '',
    });
    const xmlStart = await twimlStart.text();
    assert.ok(xmlStart.includes('<Gather input="speech"'));
    assert.ok(xmlStart.includes('Travora AI'));

    const twimlReply = await fetch(`${srv.baseUrl}/api/calls/twiml/${callId}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ SpeechResult: 'Haan swap kardo' }).toString(),
    });
    const xmlReply = await twimlReply.text();
    assert.ok(xmlReply.includes('<Say'));

    const callAfter = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}`);
    const afterRecord = callAfter.body.call as Record<string, unknown>;
    assert.ok(String(afterRecord.action_taken).startsWith('WEATHER_REPLANNED'));
  } finally {
    await srv.close();
  }
});

test('In-app internet call accept, multi-turn conversation, hangup and n8n trigger work end-to-end', async () => {
  const srv = await startVoiceTestServer({
    twilioConfig: { accountSid: '', authToken: '', fromNumber: '', publicBaseUrl: '' },
  });

  try {
    const n8nRes = await jsonFetch(`${srv.baseUrl}/api/webhooks/n8n-alert`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        event_type: 'SAFE_CHECKIN_ESCALATION',
        destination: 'Manali, Himachal Pradesh',
        trigger_voice_call: true,
        user_name: 'Priya',
        phone_number: '9988776655',
      }),
    });

    assert.equal(n8nRes.status, 200);
    const voiceCall = n8nRes.body.voice_call as Record<string, unknown>;
    assert.equal(voiceCall.active_channel, 'INTERNET_CALL');
    assert.equal(voiceCall.call_purpose, 'SAFE_CHECKIN');

    const callId = voiceCall.id as string;

    const acceptRes = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/accept`, {
      method: 'POST',
    });
    assert.equal(acceptRes.status, 200);
    assert.equal(
      (acceptRes.body.call as Record<string, unknown>).status,
      'IN_PROGRESS_IN_APP',
    );

    const turnRes = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/turn`, {
      method: 'POST',
      body: JSON.stringify({ user_message: 'Haan sab safe hai, hotel pahunch gaye' }),
    });
    assert.equal(turnRes.status, 200);
    assert.equal(turnRes.body.action_taken, 'SAFE_CHECKIN_CONFIRMED');
    assert.equal(turnRes.body.should_hangup, true);

    const hangupRes = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/hangup`, {
      method: 'POST',
      body: JSON.stringify({ summary: 'Safe check-in confirmed' }),
    });
    assert.equal(hangupRes.status, 200);
    assert.equal(
      (hangupRes.body.call as Record<string, unknown>).status,
      'COMPLETED',
    );
  } finally {
    await srv.close();
  }
});

test('Bolna AI SIM call runs first and auto-falls back to INTERNET_CALL on webhook error', async () => {
  const mockFetch: typeof fetch = async (input) => {
    const url = String(input);
    assert.ok(url.includes('api.bolna.ai/call'));
    return new Response(
      JSON.stringify({ execution_id: 'bolna-exec-999', status: 'queued' }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  };

  const srv = await startVoiceTestServer({
    twilioConfig: {
      bolnaApiKey: 'bn-test-key',
      bolnaAgentId: 'agent-uuid-123',
    },
    fetchImpl: mockFetch,
  });

  try {
    const trigger = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_name: 'Utkarsh',
        phone_number: '9876543210',
        call_purpose: 'WEATHER_ALERT',
      }),
    });

    assert.equal(trigger.status, 201);
    assert.equal(trigger.body.channel_used, 'SIM');
    assert.equal(trigger.body.fallback_triggered, false);

    const hook = await jsonFetch(`${srv.baseUrl}/api/calls/bolna-webhook`, {
      method: 'POST',
      body: JSON.stringify({
        execution_id: 'bolna-exec-999',
        status: 'error',
      }),
    });

    assert.equal(hook.status, 200);
    assert.equal(hook.body.matched, true);
    const updatedCall = hook.body.call as Record<string, unknown>;
    assert.equal(updatedCall.active_channel, 'INTERNET_CALL');
    assert.equal(updatedCall.status, 'RINGING_IN_APP');
    assert.equal(updatedCall.fallback_triggered, true);
  } finally {
    await srv.close();
  }
});

test('Signup and first login auto-trigger WELCOME_ONBOARDING call once without spamming repeat logins', async () => {
  const mockFetch: typeof fetch = async () =>
    new Response(
      JSON.stringify({ message: 'Phone number unverified on trial' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );

  const srv = await startVoiceTestServer({
    twilioConfig: {
      bolnaApiKey: 'bn-test-key',
      bolnaAgentId: 'agent-uuid-123',
    },
    fetchImpl: mockFetch,
  });

  try {
    // 1. Register via Email OTP triggers WELCOME_ONBOARDING (SIM rejected as unverified -> auto Internet Call fallback!)
    const otpReq = await jsonFetch(`${srv.baseUrl}/api/auth/register/request-otp`, {
      method: 'POST',
      body: JSON.stringify({
        name: 'Aarav',
        email: 'aarav.welcome@travora.ai',
        password: 'password123',
        whatsapp_phone: '9876501234',
        role: 'Member',
      }),
    });
    assert.equal(otpReq.status, 200);
    const devOtp = otpReq.body.dev_otp as string;
    assert.ok(/^\d{6}$/.test(devOtp));

    const reg = await jsonFetch(`${srv.baseUrl}/api/auth/register/verify-otp`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'aarav.welcome@travora.ai',
        otp: devOtp,
      }),
    });

    assert.equal(reg.status, 201);
    const welcomeCall = reg.body.welcome_call as Record<string, unknown>;
    assert.ok(welcomeCall);
    assert.equal(welcomeCall.call_purpose, 'WELCOME_ONBOARDING');
    assert.equal(welcomeCall.active_channel, 'INTERNET_CALL');
    assert.equal(welcomeCall.fallback_triggered, true);
    assert.equal(welcomeCall.status, 'RINGING_IN_APP');

    const callId = welcomeCall.id as string;

    // Query solving during welcome call
    const turn = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/turn`, {
      method: 'POST',
      body: JSON.stringify({ user_message: 'Split aur UPI kaise kaam karta hai?' }),
    });
    assert.equal(turn.status, 200);
    assert.ok(String(turn.body.reply).toLowerCase().includes('upi'));

    // 2. Subsequent login for the same user should NOT spam another welcome call
    const loginAgain = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'aarav.welcome@travora.ai',
        password: 'password123',
      }),
    });
    assert.equal(loginAgain.status, 200);
    assert.equal(loginAgain.body.welcome_call, null);

    // 3. First login of seeded Organizer triggers welcome call once, then stops on next login
    const firstOrgLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    assert.equal(firstOrgLogin.status, 200);
    assert.ok(firstOrgLogin.body.welcome_call);

    const secondOrgLogin = await jsonFetch(`${srv.baseUrl}/api/auth/login`, {
      method: 'POST',
      body: JSON.stringify({
        email: 'utkarsh@travora.ai',
        password: 'travora-demo-pass',
      }),
    });
    assert.equal(secondOrgLogin.status, 200);
    assert.equal(secondOrgLogin.body.welcome_call, null);
  } finally {
    await srv.close();
  }
});

test('Voice call records full conversation_log, flags abuse, and stores recording_url from Twilio & Bolna', async () => {
  const srv = await startVoiceTestServer({
    twilioConfig: { accountSid: '', authToken: '', fromNumber: '', publicBaseUrl: '' },
  });
  try {
    const triggered = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_name: 'Utkarsh',
        phone_number: '8087412366',
        call_purpose: 'WELCOME_ONBOARDING',
        preferred_channel: 'INTERNET_ONLY',
      }),
    });
    assert.equal(triggered.status, 201);
    const call = triggered.body.call as Record<string, unknown>;
    const callId = call.id as string;
    assert.ok(String(call.conversation_log).includes('AI:'));
    assert.equal(call.flagged_abuse, false);

    // User speaks abusive language on call -> flagged_abuse = true and recorded in conversation_log
    const turn = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/turn`, {
      method: 'POST',
      body: JSON.stringify({ user_message: 'You are stupid idiot, split batao' }),
    });
    assert.equal(turn.status, 200);
    const updatedCall = turn.body.call as Record<string, unknown>;
    assert.equal(updatedCall.flagged_abuse, true);
    assert.equal(updatedCall.flagged_reason, 'ABUSIVE_OR_HARASSMENT_LANGUAGE_DETECTED');
    assert.ok(String(updatedCall.conversation_log).includes('USER: You are stupid idiot, split batao'));
    assert.ok(String(updatedCall.conversation_log).includes('AI:'));

    // Save audio recording URL via recording endpoint
    const recRes = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/recording`, {
      method: 'POST',
      body: JSON.stringify({
        recording_url: 'https://cdn.travora.ai/recordings/call-proof-1.mp3',
      }),
    });
    assert.equal(recRes.status, 200);
    assert.equal(
      (recRes.body.call as Record<string, unknown>).recording_url,
      'https://cdn.travora.ai/recordings/call-proof-1.mp3',
    );

    // Bolna webhook extracts transcript & recording_url automatically
    const bolnaRes = await jsonFetch(`${srv.baseUrl}/api/calls/bolna-webhook`, {
      method: 'POST',
      body: JSON.stringify({
        user_data: { call_id: callId },
        status: 'completed',
        recording_url: 'https://bolna.ai/audio/exec-999.mp3',
        transcript: 'AI: Namaste Utkarsh!\nUSER: Kya bakwas weather hai, Goa plan swap karo',
      }),
    });
    assert.equal(bolnaRes.status, 200);
    const bolnaCall = bolnaRes.body.call as Record<string, unknown>;
    assert.equal(bolnaCall.recording_url, 'https://bolna.ai/audio/exec-999.mp3');
    assert.ok(String(bolnaCall.conversation_log).includes('USER: Kya bakwas weather hai, Goa plan swap karo'));
  } finally {
    await srv.close();
  }
});

test('Bolna unverified trial error falls back cleanly to INTERNET_CALL and /pending resolves by user email', async () => {
  const mockFetch: typeof fetch = async () =>
    new Response(
      JSON.stringify({ message: 'Trial accounts can only make calls to verified phone numbers.' }),
      { status: 400, headers: { 'Content-Type': 'application/json' } },
    );

  const srv = await startVoiceTestServer({
    twilioConfig: {
      bolnaApiKey: 'bn-test-key',
      bolnaAgentId: 'agent-test-1',
    },
    fetchImpl: mockFetch,
  });

  try {
    const trigger = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_id: 'usr-utkarsh',
        user_name: 'Utkarsh',
        phone_number: '9229487187',
        call_purpose: 'WELCOME_ONBOARDING',
        preferred_channel: 'HYBRID_SIM_FIRST',
      }),
    });
    assert.equal(trigger.status, 201);
    assert.equal(trigger.body.channel_used, 'INTERNET_CALL');
    assert.equal(trigger.body.fallback_triggered, true);
    assert.equal(trigger.body.fallback_reason, 'SIM_TRIAL_UNVERIFIED_NUMBER');

    const pendingByEmail = await jsonFetch(`${srv.baseUrl}/api/calls/pending?user_id=utkarsh@travora.ai`);
    assert.equal(pendingByEmail.status, 200);
    assert.equal(pendingByEmail.body.count, 1);
  } finally {
    await srv.close();
  }
});

test('CUSTOM Bolna call sends general_ai_assistant context and answers arbitrary questions without Ujjain/weather lock', async () => {
  let capturedPayload: Record<string, unknown> = {};
  const mockFetch: typeof fetch = async (input, init) => {
    const url = String(input);
    if (url.includes('api.bolna.ai/call')) {
      capturedPayload = JSON.parse(String(init?.body ?? '{}')) as Record<string, unknown>;
      return new Response(
        JSON.stringify({ execution_id: 'bolna-custom-1', status: 'queued' }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    }
    if (url.includes('en.wikipedia.org/w/api.php')) {
      return new Response(
        JSON.stringify({ query: { search: [{ title: 'Thailand' }] } }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    }
    if (url.includes('en.wikipedia.org/api/rest_v1/page/summary/Thailand')) {
      return new Response(
        JSON.stringify({
          extract: 'Thailand is a country in Southeast Asia known for Bangkok, beaches, and temples.',
        }),
        { status: 200, headers: { 'Content-Type': 'application/json' } },
      );
    }
    return new Response('{}', { status: 404 });
  };

  const srv = await startVoiceTestServer({
    twilioConfig: {
      bolnaApiKey: 'bn-test-key',
      bolnaAgentId: 'agent-custom-1',
    },
    fetchImpl: mockFetch,
  });

  try {
    const trigger = await jsonFetch(`${srv.baseUrl}/api/calls/trigger`, {
      method: 'POST',
      body: JSON.stringify({
        trip_id: 'TRIP-GOA-2026',
        user_name: 'Shashank',
        phone_number: '9730689913',
        call_purpose: 'CUSTOM',
      }),
    });

    assert.equal(trigger.status, 201);
    const userData = capturedPayload.user_data as Record<string, unknown>;
    assert.ok(userData);
    assert.equal(userData.update_type, 'general_ai_assistant');
    assert.ok(!String(userData.update_details).includes('weather alert'));

    const callId = (trigger.body.call as Record<string, unknown>).id as string;
    const opening = ((trigger.body.call as Record<string, unknown>).transcript as Array<{ text: string }>)[0].text;
    assert.ok(!opening.includes('Goa, India trip'));

    // Saying "nahi mujhe Thailand jana hai" should NOT hang up and should answer about Thailand
    const turn = await jsonFetch(`${srv.baseUrl}/api/calls/${callId}/turn`, {
      method: 'POST',
      body: JSON.stringify({ user_message: 'Nahi mujhe Thailand jana hai, wahan ke baare mein batao' }),
    });
    assert.equal(turn.status, 200);
    assert.equal(turn.body.should_hangup, false);
    assert.ok(String(turn.body.reply).includes('Thailand'));
  } finally {
    await srv.close();
  }
});
