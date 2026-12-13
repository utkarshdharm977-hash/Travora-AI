import { Router } from 'express';
import { z } from 'zod';
import type { AuthenticatedRequest, createAuthMiddleware } from '../middleware/auth.ts';
import type { TripService } from '../services/tripService.ts';

const createTripSchema = z
  .object({
    prompt: z.string().min(3).optional(),
    destination: z.string().min(2).optional(),
    days: z.number().int().min(1).max(14).optional(),
    total_budget: z.number().positive().optional(),
    vibe: z.string().min(2).optional(),
    members: z.array(z.string().min(1)).optional(),
  })
  .refine((data) => Boolean(data.prompt || data.destination), {
    message: 'Either prompt or destination is required',
  });

const createActivitySchema = z.object({
  day: z.number().int().min(1).max(14),
  time_slot: z.string().min(2),
  title: z.string().min(2),
  location: z.string().min(2),
  category: z.enum(['Beach', 'Adventure', 'Indoor', 'Food', 'Heritage', 'Picnic']),
  is_outdoor: z.boolean().optional(),
  estimated_cost: z.number().min(0).optional(),
  safety_score: z.number().int().min(1).max(100).optional(),
  insider_tip: z.string().optional(),
});

const replanSchema = z.object({
  weather_condition: z.string().optional(),
  day_number: z.number().int().min(1).max(14).optional(),
});

const triageReplanSchema = z.object({
  trip_id: z.string().optional(),
  destination: z.string().min(2).default('Goa, India'),
  event_type: z.string().default('WEATHER_CHECK'),
  weather_condition: z.string().default('CLEAR'),
  day_number: z.number().int().min(1).max(14).optional(),
  group_size: z.number().int().positive().optional(),
});

const updateTripSchema = z.object({
  members: z.array(z.string().min(1)).min(1).optional(),
  total_budget: z.number().positive().optional(),
  vibe: z.string().min(2).optional(),
});

const joinTripSchema = z
  .object({
    trip_id: z.string().min(2).optional(),
    join_code: z.string().min(3).optional(),
    member_name: z.string().min(1),
  })
  .refine((data) => Boolean(data.trip_id || data.join_code), {
    message: 'Either trip_id or join_code is required',
  });

function computeJoinCode(tripId: string): string {
  const clean = tripId.replace(/[^A-Za-z0-9]/g, '').toUpperCase();
  return `TRV-${clean.slice(-6).padStart(6, '0')}`;
}

const createExpenseSchema = z
  .object({
    natural_input: z.string().min(3).optional(),
    title: z.string().min(1).optional(),
    paid_by: z.string().min(1).optional(),
    amount: z.number().positive().optional(),
    split_among: z.array(z.string().min(1)).optional(),
    category: z.string().optional(),
    timestamp_label: z.string().optional(),
    custom_shares: z.record(z.number().min(0)).nullable().optional(),
    is_settlement: z.boolean().optional(),
  })
  .refine((data) => Boolean(data.natural_input || (data.title && data.paid_by && data.amount)), {
    message: 'Provide natural_input or structured title, paid_by, and amount',
  });

const updateExpenseSchema = z.object({
  title: z.string().min(1).optional(),
  paid_by: z.string().min(1).optional(),
  amount: z.number().positive().optional(),
  split_among: z.array(z.string().min(1)).optional(),
  category: z.string().optional(),
  timestamp_label: z.string().optional(),
  custom_shares: z.record(z.number().min(0)).nullable().optional(),
});

const createBookingSchema = z.object({
  id: z.string().optional(),
  type: z.enum(['flight', 'train', 'bus', 'stay', 'transfer', 'pass']),
  title: z.string().min(1),
  provider: z.string().min(1),
  pnr_or_ref: z.string().min(1),
  status: z.string().min(1),
  date_label: z.string().min(1),
  departure_time: z.string().default(''),
  arrival_time: z.string().default(''),
  duration_label: z.string().default(''),
  origin_code: z.string().default(''),
  origin_city: z.string().default(''),
  dest_code: z.string().default(''),
  dest_city: z.string().default(''),
  seat_or_room: z.string().default(''),
  gate_or_terminal: z.string().default(''),
  location_query: z.string().default(''),
  price_inr: z.number().min(0).optional(),
  notes: z.string().optional(),
  is_user_added: z.boolean().optional(),
  raw_qr_data: z.string().nullable().optional(),
  passenger_name: z.string().nullable().optional(),
  verification_source: z.string().nullable().optional(),
  travel_date: z.string().nullable().optional(),
  is_expired: z.boolean().optional(),
  expiry_label: z.string().nullable().optional(),
});

const updateBookingSchema = createBookingSchema.partial();

const updateChecklistSchema = z
  .object({
    item_id: z.string().min(1).optional(),
    checked: z.boolean().optional(),
    add_item: z
      .object({
        name: z.string().min(2),
        category: z.string().optional(),
        weather_triggered: z.boolean().optional(),
      })
      .optional(),
  })
  .refine((data) => Boolean(data.item_id || data.add_item), {
    message: 'Provide item_id or add_item',
  });

function handleNotFound(err: unknown, res: { status: (code: number) => { json: (body: unknown) => void } }): boolean {
  if (err instanceof Error) {
    if (err.message === 'TRIP_NOT_FOUND') {
      res.status(404).json({ error: 'TRIP_NOT_FOUND', message: 'Trip not found' });
      return true;
    }
    if (err.message === 'ACTIVITY_NOT_FOUND') {
      res.status(404).json({ error: 'ACTIVITY_NOT_FOUND', message: 'Activity not found' });
      return true;
    }
    if (err.message === 'EXPENSE_NOT_FOUND') {
      res.status(404).json({ error: 'EXPENSE_NOT_FOUND', message: 'Expense not found' });
      return true;
    }
    if (err.message === 'BOOKING_NOT_FOUND') {
      res.status(404).json({ error: 'BOOKING_NOT_FOUND', message: 'Booking not found' });
      return true;
    }
    if (err.message === 'CHECKLIST_ITEM_NOT_FOUND') {
      res.status(404).json({ error: 'CHECKLIST_ITEM_NOT_FOUND', message: 'Checklist item not found' });
      return true;
    }
  }
  return false;
}

export function createTripsRouter(
  tripService: TripService,
  authMiddleware: ReturnType<typeof createAuthMiddleware>,
): Router {
  const router = Router();

  router.post('/triage-replan', async (req, res, next) => {
    const parsed = triageReplanSchema.safeParse(req.body ?? {});
    if (!parsed.success) {
      res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
      return;
    }

    try {
      const { trip_id, weather_condition, day_number } = parsed.data;
      if (trip_id && (await tripService.getTripById(trip_id))) {
        const result = await tripService.replanForWeather(trip_id, {
          weather_condition,
          day_number,
        });
        res.json({
          status: 'replanned',
          trip_id,
          swapped_count: result.swapped_activities.length,
          swapped_activities: result.swapped_activities,
          rag_references: result.rag_references,
          advisory: result.advisory,
        });
        return;
      }

      const tempTrip = await tripService.createTrip({
        destination: parsed.data.destination,
        days: Math.max(day_number ?? 3, 3),
      });
      const result = await tripService.replanForWeather(tempTrip.id, {
        weather_condition,
        day_number,
      });
      res.json({
        status: 'replanned_new_trip',
        trip_id: tempTrip.id,
        swapped_count: result.swapped_activities.length,
        swapped_activities: result.swapped_activities,
        rag_references: result.rag_references,
        advisory: result.advisory,
      });
    } catch (err) {
      next(err);
    }
  });

  router.get('/', authMiddleware.requireAuth, async (_req, res, next) => {
    try {
      const trips = await tripService.listTrips();
      res.json({ count: trips.length, trips });
    } catch (err) {
      next(err);
    }
  });

  router.post(
    '/',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req: AuthenticatedRequest, res, next) => {
      const parsed = createTripSchema.safeParse(req.body);
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const trip = await tripService.createTrip({
          ...parsed.data,
          created_by: req.user?.sub ?? null,
        });
        res.status(201).json({ trip });
      } catch (err) {
        next(err);
      }
    },
  );

  router.post(
    '/join',
    authMiddleware.requireAuth,
    async (req, res, next) => {
      const parsed = joinTripSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const { trip_id, join_code, member_name } = parsed.data;
        let targetTrip = trip_id ? await tripService.getTripById(trip_id) : null;

        if (!targetTrip && join_code) {
          const normalized = join_code.trim().toUpperCase();
          const allTrips = await tripService.listTrips();
          const match = allTrips.find(
            (t) =>
              t.id.toUpperCase() === normalized ||
              computeJoinCode(t.id) === normalized,
          );
          if (match) {
            targetTrip = await tripService.getTripById(match.id);
          }
        }

        if (!targetTrip) {
          res.status(404).json({ error: 'TRIP_NOT_FOUND', message: 'Trip or join code not found' });
          return;
        }

        const cleanMember = member_name.trim();
        const exists = targetTrip.members.some(
          (m) => m.trim().toLowerCase() === cleanMember.toLowerCase(),
        );
        if (!exists && cleanMember.length > 0) {
          await tripService.updateTrip(targetTrip.id, {
            members: [...targetTrip.members, cleanMember],
          });
        }

        const hydrated = await tripService.getTripById(targetTrip.id);
        const settlement = await tripService.getSettlement(targetTrip.id);
        res.json({
          trip: hydrated,
          settlement,
          join_code: computeJoinCode(targetTrip.id),
        });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.get('/:id', authMiddleware.requireAuth, async (req, res, next) => {
    try {
      const trip = await tripService.getTripById(String(req.params.id));
      if (!trip) {
        res.status(404).json({ error: 'TRIP_NOT_FOUND', message: 'Trip not found' });
        return;
      }
      res.json({ trip });
    } catch (err) {
      next(err);
    }
  });

  router.patch(
    '/:id',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = updateTripSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const trip = await tripService.updateTrip(String(req.params.id), parsed.data);
        res.json({ trip });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.post(
    '/:id/activities',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = createActivitySchema.safeParse(req.body);
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const activity = await tripService.addActivity(String(req.params.id), parsed.data);
        res.status(201).json({ activity });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.delete(
    '/:id/activities/:activityId',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      try {
        await tripService.deleteActivity(String(req.params.id), String(req.params.activityId));
        res.json({ status: 'deleted', id: String(req.params.activityId) });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.post(
    '/:id/replan',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer'),
    async (req, res, next) => {
      const parsed = replanSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const result = await tripService.replanForWeather(String(req.params.id), parsed.data);
        res.json(result);
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.get('/:id/expenses', authMiddleware.requireAuth, async (req, res, next) => {
    try {
      const expenses = await tripService.listExpenses(String(req.params.id));
      res.json({ trip_id: String(req.params.id), count: expenses.length, expenses });
    } catch (err) {
      if (handleNotFound(err, res)) return;
      next(err);
    }
  });

  router.post(
    '/:id/expenses',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = createExpenseSchema.safeParse(req.body);
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const expense = await tripService.addExpense(String(req.params.id), parsed.data);
        res.status(201).json({ expense });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.patch(
    '/:id/expenses/:expenseId',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = updateExpenseSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const expense = await tripService.updateExpense(
          String(req.params.id),
          String(req.params.expenseId),
          parsed.data,
        );
        res.json({ expense });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.delete(
    '/:id/expenses/:expenseId',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      try {
        await tripService.deleteExpense(String(req.params.id), String(req.params.expenseId));
        res.json({ status: 'deleted', id: String(req.params.expenseId) });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.get('/:id/bookings', authMiddleware.requireAuth, async (req, res, next) => {
    try {
      const bookings = await tripService.listBookings(String(req.params.id));
      res.json({ trip_id: String(req.params.id), count: bookings.length, bookings });
    } catch (err) {
      if (handleNotFound(err, res)) return;
      next(err);
    }
  });

  router.post(
    '/:id/bookings',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = createBookingSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const booking = await tripService.addBooking(String(req.params.id), parsed.data);
        res.status(201).json({ booking });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.patch(
    '/:id/bookings/:bookingId',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = updateBookingSchema.safeParse(req.body ?? {});
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const booking = await tripService.updateBooking(
          String(req.params.id),
          String(req.params.bookingId),
          parsed.data,
        );
        res.json({ booking });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.delete(
    '/:id/bookings/:bookingId',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      try {
        await tripService.deleteBooking(String(req.params.id), String(req.params.bookingId));
        res.json({ status: 'deleted', id: String(req.params.bookingId) });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  router.get('/:id/settlement', authMiddleware.requireAuth, async (req, res, next) => {
    try {
      const settlement = await tripService.getSettlement(String(req.params.id));
      res.json(settlement);
    } catch (err) {
      if (handleNotFound(err, res)) return;
      next(err);
    }
  });

  router.get('/:id/checklist', authMiddleware.requireAuth, async (req, res, next) => {
    try {
      const checklist = await tripService.getChecklist(String(req.params.id));
      res.json({ trip_id: String(req.params.id), count: checklist.length, checklist });
    } catch (err) {
      if (handleNotFound(err, res)) return;
      next(err);
    }
  });

  router.patch(
    '/:id/checklist',
    authMiddleware.requireAuth,
    authMiddleware.requireRole('Organizer', 'Member'),
    async (req, res, next) => {
      const parsed = updateChecklistSchema.safeParse(req.body);
      if (!parsed.success) {
        res.status(400).json({ error: 'VALIDATION_ERROR', details: parsed.error.flatten() });
        return;
      }
      try {
        const checklist = await tripService.updateChecklist(String(req.params.id), parsed.data);
        res.json({ trip_id: String(req.params.id), checklist });
      } catch (err) {
        if (handleNotFound(err, res)) return;
        next(err);
      }
    },
  );

  return router;
}
