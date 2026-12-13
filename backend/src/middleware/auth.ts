import * as Sentry from '@sentry/node';
import type { NextFunction, Request, Response } from 'express';
import type { AuthService, AuthTokenPayload } from '../services/authService.ts';
import type { UserRole } from '../types.ts';

export interface AuthenticatedRequest extends Request {
  user?: AuthTokenPayload;
}

export function createAuthMiddleware(authService: AuthService) {
  function requireAuth(req: AuthenticatedRequest, res: Response, next: NextFunction): void {
    const header = req.headers.authorization;
    if (!header || !header.startsWith('Bearer ')) {
      res.status(401).json({ error: 'UNAUTHORIZED', message: 'Missing Bearer token' });
      return;
    }

    const token = header.slice('Bearer '.length).trim();
    const payload = authService.verifyToken(token);
    if (!payload) {
      res.status(401).json({ error: 'INVALID_TOKEN', message: 'Invalid or expired auth token' });
      return;
    }

    req.user = payload;
    Sentry.setUser({
      id: payload.sub,
      email: payload.email,
      username: payload.name,
    });
    Sentry.setTag('user.role', payload.role);
    next();
  }

  function requireRole(...allowedRoles: UserRole[]) {
    return (req: AuthenticatedRequest, res: Response, next: NextFunction): void => {
      if (!req.user) {
        res.status(401).json({ error: 'UNAUTHORIZED', message: 'Authentication required' });
        return;
      }
      if (!allowedRoles.includes(req.user.role)) {
        res.status(403).json({
          error: 'FORBIDDEN',
          message: `Role '${req.user.role}' is not permitted for this action. Required: ${allowedRoles.join(', ')}`,
        });
        return;
      }
      next();
    };
  }

  return { requireAuth, requireRole };
}
