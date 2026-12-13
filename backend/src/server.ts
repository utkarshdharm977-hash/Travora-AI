import { Sentry } from './instrument.ts';
import { createApp } from './app.ts';

process.on('unhandledRejection', (reason) => {
  console.error('[Travora Unhandled Rejection]', reason);
  Sentry.captureException(reason);
});

const port = Number.parseInt(process.env.PORT ?? '8000', 10);
const { app, db } = await createApp();

app.listen(port, '0.0.0.0', () => {
  console.log(`Travora AI Backend (${db.dialect}) listening on http://localhost:${port}`);
});
