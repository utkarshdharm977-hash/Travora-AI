import crypto from 'node:crypto';
import type { DbClient } from '../db/client.ts';
import type { UserRecord, UserRole } from '../types.ts';
import type { EmailService, OtpEmailDeliveryResult } from './emailService.ts';

export const OTP_EXPIRY_MS = 10 * 60 * 1000;
export const OTP_LOCKOUT_MS = 5 * 60 * 1000;
export const MAX_OTP_ATTEMPTS = 3;

export class AuthFlowError extends Error {
  readonly code: string;
  readonly status: number;
  readonly details?: Record<string, unknown>;

  constructor(
    code: string,
    status: number,
    message: string,
    details?: Record<string, unknown>,
  ) {
    super(message);
    this.name = 'AuthFlowError';
    this.code = code;
    this.status = status;
    this.details = details;
  }
}

export interface AuthTokenPayload {
  sub: string;
  email: string;
  name: string;
  role: UserRole;
  iat: number;
  exp: number;
}

interface RegistrationRow extends Record<string, unknown> {
  id: string;
  name: string;
  email: string;
  whatsapp_phone: string;
  role: UserRole;
  upi_handle: string;
  whatsapp_alerts_enabled: number;
  registered_at: string;
  login_count?: number;
  last_login_at?: string | null;
}

interface LoginRow extends Record<string, unknown> {
  id: string;
  user_id: string;
  email: string;
  password_hash: string;
  login_count: number;
  last_login_status: string;
  last_login_at: string | null;
  created_at: string;
}

interface OtpChallengeRow extends Record<string, unknown> {
  email: string;
  otp_hash: string;
  attempts: number;
  expires_at: string;
  locked_until: string | null;
  created_at: string;
  updated_at: string;
}

interface RegistrationOtpRow extends OtpChallengeRow {
  whatsapp_phone: string;
  name: string;
  password_hash: string;
  role: UserRole;
  whatsapp_alerts_enabled: number;
}

export function normalizeWhatsAppPhone(raw: string): string {
  let digits = raw.replace(/[^0-9]/g, '');
  if (digits.startsWith('0') && digits.length === 11) {
    digits = digits.slice(1);
  }
  if (digits.length === 10) {
    return `91${digits}`;
  }
  return digits;
}

export function isValidWhatsAppPhone(raw: string): boolean {
  const normalized = normalizeWhatsAppPhone(raw);
  return normalized.length >= 11 && normalized.length <= 15 && !/^0+$/.test(normalized);
}

export function buildUpiHandle(name: string): string {
  const slug = name.trim().toLowerCase().replace(/[^a-z0-9]/g, '') || 'traveler';
  return `${slug}@okaxis`;
}

export function hashPassword(password: string): string {
  const salt = crypto.randomBytes(16).toString('hex');
  const derived = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${derived}`;
}

export function verifyPassword(password: string, storedHash: string): boolean {
  const [salt, originalHex] = storedHash.split(':');
  if (!salt || !originalHex) return false;
  const derived = crypto.scryptSync(password, salt, 64);
  const original = Buffer.from(originalHex, 'hex');
  if (derived.length !== original.length) return false;
  return crypto.timingSafeEqual(derived, original);
}

function base64UrlEncode(input: Buffer | string): string {
  return Buffer.from(input)
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

function base64UrlDecode(input: string): Buffer {
  const padded = input.replace(/-/g, '+').replace(/_/g, '/') + '==='.slice((input.length + 3) % 4);
  return Buffer.from(padded, 'base64');
}

export function signJwt(
  payload: Omit<AuthTokenPayload, 'iat' | 'exp'>,
  secret: string,
  ttlSeconds = 86400 * 7,
): string {
  const now = Math.floor(Date.now() / 1000);
  const fullPayload: AuthTokenPayload = {
    ...payload,
    iat: now,
    exp: now + ttlSeconds,
  };
  const headerSegment = base64UrlEncode(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payloadSegment = base64UrlEncode(JSON.stringify(fullPayload));
  const signature = crypto
    .createHmac('sha256', secret)
    .update(`${headerSegment}.${payloadSegment}`)
    .digest();
  return `${headerSegment}.${payloadSegment}.${base64UrlEncode(signature)}`;
}

export function verifyJwt(token: string, secret: string): AuthTokenPayload | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  const [headerSegment, payloadSegment, sigSegment] = parts;
  const expectedSig = base64UrlEncode(
    crypto.createHmac('sha256', secret).update(`${headerSegment}.${payloadSegment}`).digest(),
  );
  const a = Buffer.from(sigSegment);
  const b = Buffer.from(expectedSig);
  if (a.length !== b.length || !crypto.timingSafeEqual(a, b)) return null;

  try {
    const parsed = JSON.parse(base64UrlDecode(payloadSegment).toString('utf8')) as AuthTokenPayload;
    if (typeof parsed.exp !== 'number' || parsed.exp < Math.floor(Date.now() / 1000)) {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

export class AuthService {
  private readonly db: DbClient;
  private readonly jwtSecret: string;
  private readonly emailService?: EmailService;
  private readonly nowFn: () => number;

  constructor(
    db: DbClient,
    jwtSecret: string,
    emailService?: EmailService,
    nowFn: () => number = () => Date.now(),
  ) {
    this.db = db;
    this.jwtSecret = jwtSecret;
    this.emailService = emailService;
    this.nowFn = nowFn;
  }

  private hashOtp(email: string, otp: string): string {
    return crypto
      .createHmac('sha256', this.jwtSecret)
      .update(`${email}:${otp}`)
      .digest('hex');
  }

  private async assertEmailAndPhoneAvailable(
    email: string,
    phone: string,
    excludeUserId?: string,
  ): Promise<void> {
    if (email) {
      const existingEmail = excludeUserId
        ? await this.db.queryOne<{ id: string }>(
            'SELECT id FROM user_registrations WHERE email = ? AND id <> ?',
            [email, excludeUserId],
          )
        : await this.db.queryOne<{ id: string }>(
            'SELECT id FROM user_registrations WHERE email = ?',
            [email],
          );
      if (existingEmail) {
        throw new AuthFlowError(
          'EMAIL_ALREADY_EXISTS',
          409,
          'An account with this email already exists',
        );
      }
    }

    if (phone) {
      const existingPhone = excludeUserId
        ? await this.db.queryOne<{ id: string }>(
            'SELECT id FROM user_registrations WHERE whatsapp_phone = ? AND id <> ?',
            [phone, excludeUserId],
          )
        : await this.db.queryOne<{ id: string }>(
            'SELECT id FROM user_registrations WHERE whatsapp_phone = ?',
            [phone],
          );
      if (existingPhone) {
        throw new AuthFlowError(
          'PHONE_ALREADY_EXISTS',
          409,
          'An account with this mobile number already exists. Only one account is allowed per mobile number.',
        );
      }
    }
  }

  private async createUserRecord(input: {
    id?: string;
    name: string;
    email: string;
    passwordHash: string;
    phone: string;
    role: UserRole;
    whatsappAlertsEnabled: number;
  }): Promise<{ user: UserRecord; token: string }> {
    const id = input.id ?? `usr-${crypto.randomUUID().slice(0, 8)}`;
    const loginId = `lgn-${id}`;
    const upiHandle = buildUpiHandle(input.name);
    const createdAt = new Date(this.nowFn()).toISOString();

    await this.db.execute(
      `INSERT INTO user_registrations
       (id, name, email, whatsapp_phone, role, upi_handle, whatsapp_alerts_enabled, registered_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        id,
        input.name,
        input.email,
        input.phone,
        input.role,
        upiHandle,
        input.whatsappAlertsEnabled,
        createdAt,
      ],
    );

    await this.db.execute(
      `INSERT INTO user_logins
       (id, user_id, email, password_hash, login_count, last_login_status, last_login_at, created_at)
       VALUES (?, ?, ?, ?, 0, 'REGISTERED', NULL, ?)
       ON CONFLICT(user_id) DO UPDATE SET
         email = excluded.email,
         password_hash = excluded.password_hash`,
      [loginId, id, input.email, input.passwordHash, createdAt],
    );

    const row = (await this.db.queryOne<RegistrationRow>(
      `SELECT r.*, l.login_count, l.last_login_at
       FROM user_registrations r
       LEFT JOIN user_logins l ON l.user_id = r.id
       WHERE r.id = ?`,
      [id],
    ))!;
    const user = this.toUserRecord(row);
    const token = signJwt(
      { sub: user.id, email: user.email, name: user.name, role: user.role },
      this.jwtSecret,
    );
    return { user, token };
  }

  private toUserRecord(row: RegistrationRow): UserRecord {
    return {
      id: row.id,
      name: row.name,
      email: row.email,
      whatsapp_phone: row.whatsapp_phone,
      role: row.role,
      whatsapp_alerts_enabled: Number(row.whatsapp_alerts_enabled) === 1,
      upi_handle: row.upi_handle || buildUpiHandle(row.name),
      created_at: row.registered_at,
      ...(row.login_count !== undefined ? { login_count: Number(row.login_count) } : {}),
      ...(row.last_login_at !== undefined ? { last_login_at: row.last_login_at } : {}),
    };
  }

  async register(input: {
    id?: string;
    name: string;
    email: string;
    password: string;
    whatsapp_phone?: string;
    role?: UserRole;
  }): Promise<{ user: UserRecord; token: string }> {
    const email = input.email.trim().toLowerCase();
    const phone = normalizeWhatsAppPhone(input.whatsapp_phone ?? '');
    await this.assertEmailAndPhoneAvailable(email, phone);

    return this.createUserRecord({
      id: input.id,
      name: input.name.trim(),
      email,
      passwordHash: hashPassword(input.password),
      phone,
      role: input.role ?? 'Member',
      whatsappAlertsEnabled: 1,
    });
  }

  async requestRegistrationOtp(input: {
    name: string;
    email: string;
    password: string;
    whatsapp_phone: string;
    role?: UserRole;
    whatsapp_alerts_enabled?: boolean;
  }): Promise<{
    email: string;
    whatsapp_phone: string;
    expires_in_seconds: number;
    max_attempts: number;
    lockout_seconds: number;
    delivery_channel: OtpEmailDeliveryResult['channel'];
    dev_otp?: string;
  }> {
    const email = input.email.trim().toLowerCase();
    const phone = normalizeWhatsAppPhone(input.whatsapp_phone);
    if (!isValidWhatsAppPhone(phone)) {
      throw new AuthFlowError(
        'INVALID_PHONE',
        400,
        'A valid mobile / WhatsApp number is required for registration',
      );
    }

    await this.assertEmailAndPhoneAvailable(email, phone);

    const nowMs = this.nowFn();
    const nowIso = new Date(nowMs).toISOString();

    const lockedRow = await this.db.queryOne<RegistrationOtpRow>(
      `SELECT * FROM registration_otps
       WHERE (email = ? OR whatsapp_phone = ?)
         AND locked_until IS NOT NULL`,
      [email, phone],
    );
    if (lockedRow?.locked_until) {
      const lockedUntilMs = Date.parse(lockedRow.locked_until);
      if (Number.isFinite(lockedUntilMs) && lockedUntilMs > nowMs) {
        const retryAfterSeconds = Math.max(1, Math.ceil((lockedUntilMs - nowMs) / 1000));
        throw new AuthFlowError(
          'OTP_LOCKED',
          429,
          `Too many wrong OTP attempts. Try again in ${Math.ceil(retryAfterSeconds / 60)} minute(s).`,
          {
            retry_after_seconds: retryAfterSeconds,
            locked_until: lockedRow.locked_until,
            attempts_remaining: 0,
          },
        );
      }
    }

    const otp = crypto.randomInt(100000, 1000000).toString();
    const otpHash = this.hashOtp(email, otp);
    const expiresAt = new Date(nowMs + OTP_EXPIRY_MS).toISOString();
    const name = input.name.trim();
    const role: UserRole = input.role ?? 'Member';
    const alertsEnabled = input.whatsapp_alerts_enabled === false ? 0 : 1;
    const passwordHash = hashPassword(input.password);

    await this.db.execute(
      `INSERT INTO registration_otps
       (email, whatsapp_phone, name, password_hash, role, whatsapp_alerts_enabled, otp_hash, attempts, expires_at, locked_until, created_at, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, 0, ?, NULL, ?, ?)
       ON CONFLICT(email) DO UPDATE SET
         whatsapp_phone = excluded.whatsapp_phone,
         name = excluded.name,
         password_hash = excluded.password_hash,
         role = excluded.role,
         whatsapp_alerts_enabled = excluded.whatsapp_alerts_enabled,
         otp_hash = excluded.otp_hash,
         attempts = 0,
         expires_at = excluded.expires_at,
         locked_until = NULL,
         updated_at = excluded.updated_at`,
      [email, phone, name, passwordHash, role, alertsEnabled, otpHash, expiresAt, nowIso, nowIso],
    );

    let delivery: OtpEmailDeliveryResult;
    if (this.emailService) {
      try {
        delivery = await this.emailService.sendRegistrationOtp({
          to: email,
          name,
          otp,
          expiresMinutes: OTP_EXPIRY_MS / 60000,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Email delivery failed';
        console.warn('[AuthService] Registration OTP email delivery failed:', msg);
        throw new AuthFlowError(
          'OTP_DELIVERY_FAILED',
          502,
          'Could not deliver email OTP from server (SMTP port blocked or provider rejected). Set BREVO_API_KEY or RESEND_API_KEY on backend.',
          { reason: msg },
        );
      }
    } else {
      delivery = {
        delivered: true,
        channel: 'DEV_CONSOLE' as const,
        ...(process.env.NODE_ENV !== 'production' ? { devOtp: otp } : {}),
      };
    }

    return {
      email,
      whatsapp_phone: phone,
      expires_in_seconds: OTP_EXPIRY_MS / 1000,
      max_attempts: MAX_OTP_ATTEMPTS,
      lockout_seconds: OTP_LOCKOUT_MS / 1000,
      delivery_channel: delivery.channel,
      ...(delivery.devOtp ? { dev_otp: delivery.devOtp } : {}),
    };
  }

  private assertOtpNotLocked(
    lockedUntil: string | null | undefined,
    nowMs: number,
    messagePrefix = 'Too many wrong OTP attempts.',
  ): void {
    if (!lockedUntil) return;
    const lockedUntilMs = Date.parse(lockedUntil);
    if (!Number.isFinite(lockedUntilMs) || lockedUntilMs <= nowMs) return;
    const retryAfterSeconds = Math.max(1, Math.ceil((lockedUntilMs - nowMs) / 1000));
    throw new AuthFlowError(
      'OTP_LOCKED',
      429,
      `${messagePrefix} Try again in ${Math.ceil(retryAfterSeconds / 60)} minute(s).`,
      {
        retry_after_seconds: retryAfterSeconds,
        locked_until: lockedUntil,
        attempts_remaining: 0,
      },
    );
  }

  private async verifyOtpChallenge<T extends OtpChallengeRow>(input: {
    table: 'registration_otps' | 'password_reset_otps';
    email: string;
    otp: string;
    notFoundMessage: string;
  }): Promise<T> {
    const email = input.email.trim().toLowerCase();
    const otp = input.otp.trim();
    const row = await this.db.queryOne<T>(
      `SELECT * FROM ${input.table} WHERE email = ?`,
      [email],
    );
    if (!row) {
      throw new AuthFlowError('OTP_NOT_FOUND', 404, input.notFoundMessage);
    }

    const nowMs = this.nowFn();
    const nowIso = new Date(nowMs).toISOString();
    this.assertOtpNotLocked(
      row.locked_until,
      nowMs,
      'Too many wrong OTP attempts. Verification is locked.',
    );

    const expiresAtMs = Date.parse(row.expires_at);
    if (!row.otp_hash || !Number.isFinite(expiresAtMs) || expiresAtMs <= nowMs) {
      throw new AuthFlowError(
        'OTP_EXPIRED',
        410,
        'Your email OTP has expired. Please request a new OTP.',
      );
    }

    const expectedHash = this.hashOtp(email, otp);
    const providedBuf = Buffer.from(expectedHash, 'utf8');
    const storedBuf = Buffer.from(row.otp_hash, 'utf8');
    const isMatch =
      providedBuf.length === storedBuf.length &&
      crypto.timingSafeEqual(providedBuf, storedBuf);

    if (!isMatch) {
      const nextAttempts = Number(row.attempts) + 1;
      if (nextAttempts >= MAX_OTP_ATTEMPTS) {
        const lockedUntil = new Date(nowMs + OTP_LOCKOUT_MS).toISOString();
        await this.db.execute(
          `UPDATE ${input.table}
           SET attempts = ?, otp_hash = '', locked_until = ?, updated_at = ?
           WHERE email = ?`,
          [nextAttempts, lockedUntil, nowIso, email],
        );
        throw new AuthFlowError(
          'OTP_LOCKED',
          429,
          '3 wrong OTP attempts entered. Verification is locked for 5 minutes.',
          {
            retry_after_seconds: OTP_LOCKOUT_MS / 1000,
            locked_until: lockedUntil,
            attempts_remaining: 0,
          },
        );
      }

      const attemptsRemaining = MAX_OTP_ATTEMPTS - nextAttempts;
      await this.db.execute(
        `UPDATE ${input.table}
         SET attempts = ?, updated_at = ?
         WHERE email = ?`,
        [nextAttempts, nowIso, email],
      );
      throw new AuthFlowError(
        'INVALID_OTP',
        400,
        `Incorrect OTP. ${attemptsRemaining} attempt${attemptsRemaining === 1 ? '' : 's'} remaining.`,
        {
          attempts_remaining: attemptsRemaining,
          max_attempts: MAX_OTP_ATTEMPTS,
        },
      );
    }

    return row;
  }

  async verifyRegistrationOtp(input: {
    email: string;
    otp: string;
  }): Promise<{ user: UserRecord; token: string }> {
    const email = input.email.trim().toLowerCase();
    const row = await this.verifyOtpChallenge<RegistrationOtpRow>({
      table: 'registration_otps',
      email,
      otp: input.otp,
      notFoundMessage: 'No pending registration OTP found for this email. Please request a new OTP.',
    });

    await this.assertEmailAndPhoneAvailable(email, row.whatsapp_phone);
    const created = await this.createUserRecord({
      name: row.name,
      email,
      passwordHash: row.password_hash,
      phone: row.whatsapp_phone,
      role: row.role,
      whatsappAlertsEnabled: Number(row.whatsapp_alerts_enabled) === 1 ? 1 : 0,
    });
    await this.db.execute('DELETE FROM registration_otps WHERE email = ?', [email]);
    return created;
  }

  async login(
    emailInput: string,
    password: string,
    whatsappPhoneInput?: string,
  ): Promise<{ user: UserRecord; token: string } | null> {
    const email = emailInput.trim().toLowerCase();
    const normalizedPhone = whatsappPhoneInput ? normalizeWhatsAppPhone(whatsappPhoneInput) : '';
    const digitsOnly = whatsappPhoneInput ? whatsappPhoneInput.replace(/[^0-9]/g, '') : '';
    const last10 = digitsOnly.length >= 10 ? digitsOnly.slice(-10) : '';
    const phoneCandidates = whatsappPhoneInput
      ? Array.from(
          new Set(
            [
              normalizedPhone,
              whatsappPhoneInput.trim(),
              digitsOnly,
              last10,
              last10 ? `91${last10}` : '',
              last10 ? `+91${last10}` : '',
              last10 ? `0${last10}` : '',
              normalizedPhone.length === 12 && normalizedPhone.startsWith('91')
                ? normalizedPhone.slice(2)
                : normalizedPhone,
              normalizedPhone.startsWith('+') ? normalizedPhone : `+${normalizedPhone}`,
            ].filter(Boolean),
          ),
        )
      : [];

    let loginRow: LoginRow | null = null;
    if (email) {
      loginRow = await this.db.queryOne<LoginRow>(
        'SELECT * FROM user_logins WHERE LOWER(email) = ?',
        [email],
      );
    }
    if (!loginRow && phoneCandidates.length > 0) {
      const placeholders = phoneCandidates.map(() => '?').join(', ');
      loginRow = await this.db.queryOne<LoginRow>(
        `SELECT l.*
         FROM user_logins l
         INNER JOIN user_registrations r ON r.id = l.user_id
         WHERE r.whatsapp_phone IN (${placeholders})
         LIMIT 1`,
        phoneCandidates,
      );
    }
    if (!loginRow) {
      let orphanReg: RegistrationRow | null = null;
      if (email) {
        orphanReg = await this.db.queryOne<RegistrationRow>(
          'SELECT * FROM user_registrations WHERE LOWER(email) = ? LIMIT 1',
          [email],
        );
      }
      if (!orphanReg && phoneCandidates.length > 0) {
        const placeholders = phoneCandidates.map(() => '?').join(', ');
        orphanReg = await this.db.queryOne<RegistrationRow>(
          `SELECT * FROM user_registrations WHERE whatsapp_phone IN (${placeholders}) LIMIT 1`,
          phoneCandidates,
        );
      }
      if (orphanReg) {
        throw new AuthFlowError(
          'PASSWORD_RESET_REQUIRED',
          401,
          `Account login setup needs a quick password reset. Tap "Forgot Password?" with ${orphanReg.email} to set your password.`,
          { email: orphanReg.email },
        );
      }
      return null;
    }

    const now = new Date(this.nowFn()).toISOString();
    const passwordMatches =
      verifyPassword(password, loginRow.password_hash) ||
      (password.trim() !== password && verifyPassword(password.trim(), loginRow.password_hash));
    if (!passwordMatches) {
      await this.db.execute(
        `UPDATE user_logins SET last_login_status = 'FAILED', last_login_at = ? WHERE id = ?`,
        [now, loginRow.id],
      );
      return null;
    }

    await this.db.execute(
      `UPDATE user_logins
       SET login_count = login_count + 1, last_login_status = 'SUCCESS', last_login_at = ?
       WHERE id = ?`,
      [now, loginRow.id],
    );

    const regRow = await this.db.queryOne<RegistrationRow>(
      `SELECT r.*, l.login_count, l.last_login_at
       FROM user_registrations r
       LEFT JOIN user_logins l ON l.user_id = r.id
       WHERE r.id = ?`,
      [loginRow.user_id],
    );
    if (!regRow) {
      return null;
    }

    const user = this.toUserRecord(regRow);
    const token = signJwt(
      { sub: user.id, email: user.email, name: user.name, role: user.role },
      this.jwtSecret,
    );
    return { user, token };
  }

  async getById(id: string): Promise<UserRecord | null> {
    const row = await this.db.queryOne<RegistrationRow>(
      `SELECT r.*, l.login_count, l.last_login_at
       FROM user_registrations r
       LEFT JOIN user_logins l ON l.user_id = r.id
       WHERE r.id = ?`,
      [id],
    );
    return row ? this.toUserRecord(row) : null;
  }

  async updateProfile(
    id: string,
    patch: {
      name?: string;
      whatsapp_phone?: string;
      whatsapp_alerts_enabled?: boolean;
      role?: UserRole;
    },
  ): Promise<UserRecord | null> {
    const existing = await this.db.queryOne<RegistrationRow>(
      'SELECT * FROM user_registrations WHERE id = ?',
      [id],
    );
    if (!existing) return null;

    const name = patch.name?.trim() || existing.name;
    let phone = existing.whatsapp_phone;
    if (patch.whatsapp_phone !== undefined) {
      phone = normalizeWhatsAppPhone(patch.whatsapp_phone);
      if (!isValidWhatsAppPhone(phone)) {
        throw new AuthFlowError(
          'INVALID_PHONE',
          400,
          'A valid mobile / WhatsApp number is required',
        );
      }
      await this.assertEmailAndPhoneAvailable('', phone, id);
    }
    const alertsEnabled =
      patch.whatsapp_alerts_enabled !== undefined
        ? patch.whatsapp_alerts_enabled
          ? 1
          : 0
        : Number(existing.whatsapp_alerts_enabled);
    const role = patch.role ?? existing.role;
    const upiHandle = buildUpiHandle(name);

    await this.db.execute(
      `UPDATE user_registrations
       SET name = ?, whatsapp_phone = ?, whatsapp_alerts_enabled = ?, role = ?, upi_handle = ?
       WHERE id = ?`,
      [name, phone, alertsEnabled, role, upiHandle, id],
    );

    return this.getById(id);
  }

  async requestPasswordResetOtp(emailInput: string): Promise<{
    email: string;
    expires_in_seconds: number;
    max_attempts: number;
    lockout_seconds: number;
    delivery_channel: OtpEmailDeliveryResult['channel'];
    dev_otp?: string;
  }> {
    const email = emailInput.trim().toLowerCase();
    const account = await this.db.queryOne<{ id: string; name: string; email: string }>(
      `SELECT id, name, email
       FROM user_registrations
       WHERE LOWER(email) = ?`,
      [email],
    );
    if (!account) {
      throw new AuthFlowError(
        'EMAIL_NOT_FOUND',
        404,
        'No account found with this email address. Please register first.',
      );
    }

    const nowMs = this.nowFn();
    const nowIso = new Date(nowMs).toISOString();
    const existing = await this.db.queryOne<OtpChallengeRow>(
      'SELECT * FROM password_reset_otps WHERE email = ?',
      [email],
    );
    this.assertOtpNotLocked(existing?.locked_until, nowMs);

    const otp = crypto.randomInt(100000, 1000000).toString();
    const otpHash = this.hashOtp(email, otp);
    const expiresAt = new Date(nowMs + OTP_EXPIRY_MS).toISOString();

    await this.db.execute(
      `INSERT INTO password_reset_otps
       (email, otp_hash, attempts, expires_at, locked_until, created_at, updated_at)
       VALUES (?, ?, 0, ?, NULL, ?, ?)
       ON CONFLICT(email) DO UPDATE SET
         otp_hash = excluded.otp_hash,
         attempts = 0,
         expires_at = excluded.expires_at,
         locked_until = NULL,
         updated_at = excluded.updated_at`,
      [email, otpHash, expiresAt, nowIso, nowIso],
    );

    let delivery: OtpEmailDeliveryResult;
    if (this.emailService) {
      try {
        delivery = await this.emailService.sendPasswordResetOtp({
          to: email,
          name: account.name,
          otp,
          expiresMinutes: OTP_EXPIRY_MS / 60000,
        });
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'Email delivery failed';
        console.warn('[AuthService] Password reset OTP email delivery failed:', msg);
        throw new AuthFlowError(
          'OTP_DELIVERY_FAILED',
          502,
          'Could not deliver password reset OTP from server (SMTP port blocked or provider rejected). Set BREVO_API_KEY or RESEND_API_KEY on backend.',
          { reason: msg },
        );
      }
    } else {
      delivery = {
        delivered: true,
        channel: 'DEV_CONSOLE' as const,
        ...(process.env.NODE_ENV !== 'production' ? { devOtp: otp } : {}),
      };
    }

    return {
      email,
      expires_in_seconds: OTP_EXPIRY_MS / 1000,
      max_attempts: MAX_OTP_ATTEMPTS,
      lockout_seconds: OTP_LOCKOUT_MS / 1000,
      delivery_channel: delivery.channel,
      ...(delivery.devOtp ? { dev_otp: delivery.devOtp } : {}),
    };
  }

  async resetPasswordWithOtp(input: {
    email: string;
    otp: string;
    newPassword: string;
  }): Promise<{ email: string }> {
    const email = input.email.trim().toLowerCase();
    const newPassword = input.newPassword.trim();
    if (newPassword.length < 4) {
      throw new AuthFlowError(
        'INVALID_PASSWORD',
        400,
        'New password must be at least 4 characters.',
      );
    }

    await this.verifyOtpChallenge<OtpChallengeRow>({
      table: 'password_reset_otps',
      email,
      otp: input.otp,
      notFoundMessage: 'No pending password reset OTP found for this email. Please request a new OTP.',
    });

    const regRow = await this.db.queryOne<{ id: string; email: string }>(
      'SELECT id, email FROM user_registrations WHERE LOWER(email) = ?',
      [email],
    );
    if (!regRow) {
      throw new AuthFlowError('USER_NOT_FOUND', 404, 'Account not found.');
    }

    const updatedHash = hashPassword(newPassword);
    const nowIso = new Date(this.nowFn()).toISOString();
    await this.db.execute(
      `INSERT INTO user_logins
       (id, user_id, email, password_hash, login_count, last_login_status, last_login_at, created_at)
       VALUES (?, ?, ?, ?, 0, 'PASSWORD_RESET', NULL, ?)
       ON CONFLICT(user_id) DO UPDATE SET
         email = excluded.email,
         password_hash = excluded.password_hash`,
      [`lgn-${regRow.id}`, regRow.id, regRow.email, updatedHash, nowIso],
    );
    await this.db.execute('DELETE FROM password_reset_otps WHERE email = ?', [email]);

    return { email: regRow.email };
  }

  verifyToken(token: string): AuthTokenPayload | null {
    return verifyJwt(token, this.jwtSecret);
  }
}
