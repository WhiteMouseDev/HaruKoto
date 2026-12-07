export const PASSWORD_RECOVERY_PATH = '/auth/reset-password';

export function isPasswordRecoveryRequest(path?: string): boolean {
  if (!path) return false;

  try {
    const url = new URL(
      path.replace(/^(?:GET|HEAD|POST|OPTIONS) /, ''),
      'http://localhost'
    );
    return url.pathname.replace(/\/$/, '') === PASSWORD_RECOVERY_PATH;
  } catch {
    return false;
  }
}

export function isPasswordRecoveryEvent(event: {
  request?: { url?: string };
  transaction?: string;
}): boolean {
  return (
    isPasswordRecoveryRequest(event.request?.url) ||
    isPasswordRecoveryRequest(event.transaction)
  );
}
