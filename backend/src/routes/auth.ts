import { Router, type NextFunction, type Response } from 'express';
import { z } from 'zod';
import type { AuthenticatedRequest, createAuthMiddleware } from '../middleware/auth.ts';
import { AuthFlowError, type AuthService } from '../services/authService.ts';
import type { VoiceCallService } from '../services/voiceCallService.ts';

const requestOtpSchema = z.object({
  name: z.string().min(2).max(80),
  email: z.string().email(),
  password: z.string().min(4).max(128),
  whatsapp_phone: z.string().trim().min(10, 'Mobile / WhatsApp number is required'),
  role: z.enum(['Organizer', 'Member', 'Guest']).optional(),
  whatsapp_alerts_enabled: z.boolean().optional(),
});

const verifyOtpSchema = z.object({
  email: z.string().email(),
  otp: z.string().trim().regex(/^\d{6}$/, 'Enter the 6-digit OTP'),
});

const forgotPasswordRequestSchema = z.object({
  email: z.string().email('Enter a valid email address'),
});

const forgotPasswordResetSchema = z
  .object({
    email: z.string().email('Enter a valid email address'),
    otp: z.string().trim().regex(/^\d{6}$/, 'Enter the 6-digit OTP'),
    new_password: z.string().min(4, 'Password must be at least 4 characters').max(128).optional(),
    password: z.string().min(4, 'Password must be at least 4 characters').max(128).optional(),
  })
  .refine((d) => Boolean((d.new_password ?? d.password ?? '').trim().length >= 4), {
    message: 'New password must be at least 4 characters',
  });

const loginSchema = z
  .object({
    email: z.string().email().optional(),
    whatsapp_phone: z.string().min(6).optional(),
    password: z.string().min(1),
    force_welcome_call: z.boolean().optional(),
  })
  .refine((d) => Boolean(d.email || d.whatsapp_phone), {
    message: 'Either email or whatsapp_phone is required',
  });

const updateProfileSchema = z.object({
  name: z.string().min(2).max(80).optional(),
  whatsapp_phone: z.string().trim().min(10).optional(),
  whatsapp_alerts_enabled: z.boolean().optional(),
  role: z.enum(['Organizer', 'Member', 'Guest']).optional(),
});

function handleAuthError(err: unknown, res: Response, next: NextFunction): void {
  if (err instanceof AuthFlowError) {
    res.status(err.status).json({
      error: err.code,
      message: err.message,
      ...(err.details ?? {}),
    });
    return;
  }
  if (err instanceof Error && err.message === 'EMAIL_ALREADY_EXISTS') {
    res
      .status(409)
      .json({ error: 'EMAIL_ALREADY_EXISTS', message: 'An account with this email already exists' });
    return;
  }
  next(err);
}

async function maybeTriggerWelcomeCall(
  voiceCallService: VoiceCallService | undefined,
  user: { id: string; name: string; whatsapp_phone: string; whatsapp_alerts_enabled: boolean },
  force = false,
) {
  if (!voiceCallService || !user.whatsapp_alerts_enabled || !user.whatsapp_phone) {
    return null;
  }
  try {
    return await voiceCallService.triggerWelcomeCallIfFirstTime({
      userId: user.id,
      userName: user.name,
      phoneNumber: user.whatsapp_phone,
      force,
    });
  } catch {
    // Never block auth if welcome call fails.
    return null;
  }
}

export function createAuthRouter(
  authService: AuthService,
  authMiddleware: ReturnType<typeof createAuthMiddleware>,
  voiceCallService?: VoiceCallService,
): Router {
  const router = Router();

  router.post('/register/request-otp', async (req, res, next) => {
    const parsed = requestOtpSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({
        error: 'VALIDATION_ERROR',
        message: parsed.error.issues[0]?.message ?? 'Please check your registration details.',
        details: parsed.error.flatten(),
      });
      return;
    }

    try {
      const result = await authService.requestRegistrationOtp(parsed.data);
      res.json({
        status: 'OTP_SENT',
        message: 'Verification OTP sent to your email address.',
        ...result,
      });
    } catch (err) {
      handleAuthError(err, res, next);
    }
  });

  router.post('/register/verify-otp', async (req, res, next) => {
    const parsed = verifyOtpSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const result = await authService.verifyRegistrationOtp(parsed.data);
      const welcomeCall = await maybeTriggerWelcomeCall(voiceCallService, result.user);
      res.status(201).json({ ...result, welcome_call: welcomeCall });
    } catch (err) {
      handleAuthError(err, res, next);
    }
  });

  router.post('/register', async (req, res, next) => {
    if (req.body && typeof req.body.otp === 'string' && req.body.otp.trim().length > 0) {
      const parsedVerify = verifyOtpSchema.safeParse(req.body);
      if (!parsedVerify.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsedVerify.error.flatten() });
        return;
      }
      try {
        const result = await authService.verifyRegistrationOtp(parsedVerify.data);
        const welcomeCall = await maybeTriggerWelcomeCall(voiceCallService, result.user);
        res.status(201).json({ ...result, welcome_call: welcomeCall });
      } catch (err) {
        handleAuthError(err, res, next);
      }
      return;
    }

    const parsed = requestOtpSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    res.status(400).json({
      error: 'EMAIL_OTP_REQUIRED',
      message:
        'Email OTP verification is required before creating an account. Request OTP at /api/auth/register/request-otp and verify at /api/auth/register/verify-otp.',
    });
  });

  router.post('/login', async (req, res, next) => {
    const parsed = loginSchema.safeParse(req.body);
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const result = await authService.login(
        parsed.data.email ?? '',
        parsed.data.password,
        parsed.data.whatsapp_phone,
      );
      if (!result) {
        res.status(401).json({ error: 'INVALID_CREDENTIALS', message: 'Invalid credentials' });
        return;
      }
      const welcomeCall = await maybeTriggerWelcomeCall(
        voiceCallService,
        result.user,
        Boolean(parsed.data.force_welcome_call),
      );
      res.json({ ...result, welcome_call: welcomeCall });
    } catch (err) {
      handleAuthError(err, res, next);
    }
  });

  router.get('/me', authMiddleware.requireAuth, async (req: AuthenticatedRequest, res, next) => {
    try {
      const user = req.user ? await authService.getById(req.user.sub) : null;
      if (!user) {
        res.status(404).json({ error: 'USER_NOT_FOUND' });
        return;
      }
      res.json({ user });
    } catch (err) {
      next(err);
    }
  });

  router.patch('/me', authMiddleware.requireAuth, async (req: AuthenticatedRequest, res, next) => {
    const parsed = updateProfileSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const user = req.user ? await authService.updateProfile(req.user.sub, parsed.data) : null;
      if (!user) {
        res.status(404).json({ error: 'USER_NOT_FOUND' });
        return;
      }
      res.json({ user });
    } catch (err) {
      handleAuthError(err, res, next);
    }
  });

  router.post('/forgot-password/request-otp', async (req, res, next) => {
    const parsed = forgotPasswordRequestSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({
        error: 'VALIDATION_ERROR',
        message: parsed.error.issues[0]?.message ?? 'Please enter a valid email address.',
        details: parsed.error.flatten(),
      });
      return;
    }

    try {
      const result = await authService.requestPasswordResetOtp(parsed.data.email);
      res.json({
        status: 'OTP_SENT',
        message: 'Password reset OTP sent to your email address.',
        ...result,
      });
    } catch (err) {
      handleAuthError(err, res, next);
    }
  });

  router.post('/forgot-password/reset', async (req, res, next) => {
    const parsed = forgotPasswordResetSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({
        error: 'VALIDATION_ERROR',
        message: parsed.error.issues[0]?.message ?? 'Please check your OTP and new password.',
        details: parsed.error.flatten(),
      });
      return;
    }

    try {
      const newPassword = (parsed.data.new_password ?? parsed.data.password ?? '').trim();
      const result = await authService.resetPasswordWithOtp({
        email: parsed.data.email,
        otp: parsed.data.otp,
        newPassword,
      });
      res.json({
        status: 'PASSWORD_RESET',
        message: 'Password updated successfully. You can now log in.',
        ...result,
      });
    } catch (err) {
      handleAuthError(err, res, next);
    }
  });

  return router;
}
