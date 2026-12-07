import * as Sentry from '@sentry/nextjs';
import { isPasswordRecoveryEvent } from './src/lib/password-recovery-path';

Sentry.init({
  dsn: process.env.NEXT_PUBLIC_SENTRY_DSN,
  enabled: process.env.NODE_ENV === 'production',

  tracesSampleRate: 0.1,
  beforeSend: (event) => (isPasswordRecoveryEvent(event) ? null : event),
  beforeSendTransaction: (event) =>
    isPasswordRecoveryEvent(event) ? null : event,
});
