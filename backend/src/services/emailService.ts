import nodemailer, { type Transporter } from 'nodemailer';

export interface EmailServiceConfig {
  smtpHost?: string;
  smtpPort?: number;
  smtpSecure?: boolean;
  smtpUser?: string;
  smtpPass?: string;
  smtpFrom?: string;
  gmailUser?: string;
  gmailAppPassword?: string;
  brevoApiKey?: string;
  resendApiKey?: string;
  fetchImpl?: typeof fetch;
  sendHandler?: (payload: {
    to: string;
    subject: string;
    text: string;
    html: string;
    otp: string;
  }) => Promise<void>;
}

export interface OtpEmailDeliveryResult {
  delivered: boolean;
  channel: 'BREVO_API' | 'RESEND_API' | 'SMTP' | 'CUSTOM' | 'DEV_CONSOLE';
  devOtp?: string;
}

export class EmailService {
  private readonly transporter: Transporter | null;
  private readonly fromAddress: string;
  private readonly brevoApiKey: string;
  private readonly resendApiKey: string;
  private readonly fetchImpl: typeof fetch;
  private readonly sendHandler?: EmailServiceConfig['sendHandler'];

  constructor(config: EmailServiceConfig = {}) {
    this.sendHandler = config.sendHandler;
    this.fetchImpl = config.fetchImpl ?? fetch;
    this.brevoApiKey = (config.brevoApiKey ?? process.env.BREVO_API_KEY ?? '').trim();
    this.resendApiKey = (config.resendApiKey ?? process.env.RESEND_API_KEY ?? '').trim();

    const gmailUser = (config.gmailUser ?? process.env.GMAIL_USER ?? '').trim();
    const gmailPass = (config.gmailAppPassword ?? process.env.GMAIL_APP_PASSWORD ?? '').trim();

    const host = (config.smtpHost ?? process.env.SMTP_HOST ?? (gmailUser && gmailPass ? 'smtp.gmail.com' : '')).trim();
    const user = (config.smtpUser ?? process.env.SMTP_USER ?? gmailUser).trim();
    const pass = (config.smtpPass ?? process.env.SMTP_PASS ?? gmailPass).trim();
    const portRaw = config.smtpPort ?? Number(process.env.SMTP_PORT ?? (host === 'smtp.gmail.com' ? 465 : 587));
    const port = Number.isFinite(portRaw) && portRaw > 0 ? portRaw : 587;
    const secure =
      config.smtpSecure ??
      (process.env.SMTP_SECURE
        ? process.env.SMTP_SECURE.toLowerCase() === 'true'
        : port === 465);

    this.fromAddress = (
      config.smtpFrom ??
      process.env.SMTP_FROM ??
      (user ? `Travora AI <${user}>` : 'Travora AI <no-reply@travora.ai>')
    ).trim();

    if (host && user && pass) {
      this.transporter = nodemailer.createTransport({
        host,
        port,
        secure,
        auth: { user, pass },
        // Fail fast when cloud hosts (e.g., Railway) block outbound SMTP ports 465/587.
        connectionTimeout: 4500,
        greetingTimeout: 4500,
        socketTimeout: 6000,
      });
    } else {
      this.transporter = null;
    }
  }

  get deliveryChannelMode(): OtpEmailDeliveryResult['channel'] {
    if (this.sendHandler) return 'CUSTOM';
    if (this.brevoApiKey) return 'BREVO_API';
    if (this.resendApiKey) return 'RESEND_API';
    if (this.transporter) return 'SMTP';
    return 'DEV_CONSOLE';
  }

  get isSmtpConfigured(): boolean {
    return this.transporter !== null || Boolean(this.brevoApiKey) || Boolean(this.resendApiKey);
  }

  async sendRegistrationOtp(input: {
    to: string;
    name: string;
    otp: string;
    expiresMinutes: number;
  }): Promise<OtpEmailDeliveryResult> {
    return this.sendOtpEmail({
      to: input.to,
      name: input.name,
      otp: input.otp,
      expiresMinutes: input.expiresMinutes,
      subject: `${input.otp} is your Travora AI verification code`,
      heading: 'Verify your Travora AI account',
      actionText: 'finish creating your account',
      textLabel: 'registration OTP',
      devLabel: 'Registration OTP',
    });
  }

  async sendPasswordResetOtp(input: {
    to: string;
    name: string;
    otp: string;
    expiresMinutes: number;
  }): Promise<OtpEmailDeliveryResult> {
    return this.sendOtpEmail({
      to: input.to,
      name: input.name,
      otp: input.otp,
      expiresMinutes: input.expiresMinutes,
      subject: `${input.otp} is your Travora AI password reset code`,
      heading: 'Reset your Travora AI password',
      actionText: 'reset your password',
      textLabel: 'password reset OTP',
      devLabel: 'Password Reset OTP',
    });
  }

  private async sendOtpEmail(input: {
    to: string;
    name: string;
    otp: string;
    expiresMinutes: number;
    subject: string;
    heading: string;
    actionText: string;
    textLabel: string;
    devLabel: string;
  }): Promise<OtpEmailDeliveryResult> {
    const safeName = input.name.trim() || 'Traveler';
    const text = [
      `Hi ${safeName},`,
      '',
      `Your Travora AI ${input.textLabel} is: ${input.otp}`,
      '',
      `This code expires in ${input.expiresMinutes} minutes.`,
      'For security, entering 3 wrong codes will lock OTP verification for 5 minutes.',
      '',
      'If you did not request this, you can safely ignore this email.',
    ].join('\n');

    const html = `
      <div style="font-family: 'Segoe UI', Arial, sans-serif; max-width: 520px; margin: 0 auto; padding: 24px; background: #f5f9f4; border-radius: 16px; border: 1px solid #d4e3d2;">
        <h2 style="margin: 0 0 8px; color: #1f3d25;">${input.heading}</h2>
        <p style="margin: 0 0 18px; color: #364d3a; font-size: 14px;">
          Hi <strong>${safeName.replace(/[<>&"]/g, '')}</strong>, enter this 6-digit code to ${input.actionText}:
        </p>
        <div style="text-align: center; padding: 16px; background: #ffffff; border-radius: 12px; border: 1px dashed #4a7852; margin-bottom: 18px;">
          <span style="font-size: 30px; font-weight: 800; letter-spacing: 8px; color: #1f3d25;">${input.otp}</span>
        </div>
        <p style="margin: 0; color: #4c6450; font-size: 12px; line-height: 1.5;">
          Valid for <strong>${input.expiresMinutes} minutes</strong>. Max <strong>3 wrong attempts</strong> allowed (after 3 wrong tries, verification pauses for 5 minutes).
        </p>
      </div>
    `.trim();

    if (this.sendHandler) {
      await this.sendHandler({
        to: input.to,
        subject: input.subject,
        text,
        html,
        otp: input.otp,
      });
      return { delivered: true, channel: 'CUSTOM' };
    }

    if (this.brevoApiKey) {
      const sender = this.parseSenderAddress(this.fromAddress);
      const resp = await this.fetchImpl('https://api.brevo.com/v3/smtp/email', {
        method: 'POST',
        headers: {
          'api-key': this.brevoApiKey,
          'Content-Type': 'application/json',
          Accept: 'application/json',
        },
        body: JSON.stringify({
          sender,
          to: [{ email: input.to, name: safeName }],
          subject: input.subject,
          textContent: text,
          htmlContent: html,
        }),
        signal: AbortSignal.timeout(8000),
      });
      if (!resp.ok) {
        const errBody = await resp.text().catch(() => '');
        throw new Error(`Brevo API error (${resp.status}): ${errBody.slice(0, 180)}`);
      }
      return { delivered: true, channel: 'BREVO_API' };
    }

    if (this.resendApiKey) {
      const resp = await this.fetchImpl('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${this.resendApiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          from: this.fromAddress,
          to: [input.to],
          subject: input.subject,
          text,
          html,
        }),
        signal: AbortSignal.timeout(8000),
      });
      if (!resp.ok) {
        const errBody = await resp.text().catch(() => '');
        throw new Error(`Resend API error (${resp.status}): ${errBody.slice(0, 180)}`);
      }
      return { delivered: true, channel: 'RESEND_API' };
    }

    if (this.transporter) {
      await this.transporter.sendMail({
        from: this.fromAddress,
        to: input.to,
        subject: input.subject,
        text,
        html,
      });
      return { delivered: true, channel: 'SMTP' };
    }

    // Local dev / test fallback when SMTP/HTTPS email credentials are not configured.
    if (!process.env.NODE_TEST_CONTEXT) {
      console.info(`[EmailService Dev Fallback] ${input.devLabel} for ${input.to}: ${input.otp}`);
    }
    return {
      delivered: true,
      channel: 'DEV_CONSOLE',
      ...(process.env.NODE_ENV !== 'production' ? { devOtp: input.otp } : {}),
    };
  }

  private parseSenderAddress(raw: string): { name: string; email: string } {
    const cleaned = raw.replace(/^"|"$/g, '').trim();
    const match = cleaned.match(/^(.+?)\s*<([^<>@\s]+@[^<>@\s]+)>$/);
    if (match) {
      return { name: match[1].trim().replace(/^"|"$/g, '') || 'Travora AI', email: match[2].trim() };
    }
    return { name: 'Travora AI', email: cleaned || 'no-reply@travora.ai' };
  }
}
