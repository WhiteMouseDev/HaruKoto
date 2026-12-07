// @vitest-environment node
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { GET, POST } from '@/app/auth/reset-password/route';
import { isPasswordRecoveryEvent } from '@/lib/password-recovery-path';

const mocks = vi.hoisted(() => ({
  createClient: vi.fn(),
  verifyOtp: vi.fn(),
  updateUser: vi.fn(),
  signOut: vi.fn(),
}));

vi.mock('@supabase/supabase-js', () => ({ createClient: mocks.createClient }));

const origin = 'https://app.example.test';
const path = '/auth/reset-password';
const token = 'a'.repeat(56);
const password = '새로운 비밀번호 123!';
const user = { id: 'verified-user' };

function submit(
  overrides: Record<string, string> = {},
  headers: Record<string, string> = {}
) {
  return new Request(`${origin}${path}`, {
    method: 'POST',
    headers: {
      // Fetch sends an opaque Origin for no-referrer form navigation.
      origin: 'null',
      'sec-fetch-site': 'same-origin',
      cookie: 'sb-auth-token=existing-unrelated-session',
      ...headers,
    },
    body: new URLSearchParams({
      token_hash: token,
      password,
      confirm_password: password,
      ...overrides,
    }),
  });
}

beforeEach(() => {
  vi.resetAllMocks();
  mocks.createClient.mockReturnValue({
    auth: {
      verifyOtp: mocks.verifyOtp,
      updateUser: mocks.updateUser,
      signOut: mocks.signOut,
    },
  });
  mocks.verifyOtp.mockResolvedValue({
    data: { user, session: { user } },
    error: null,
  });
  mocks.updateUser.mockResolvedValue({ error: null });
  mocks.signOut.mockResolvedValue({ error: null });
});

describe('email password recovery', () => {
  it('renders the emailed link without redeeming it or setting cookies', async () => {
    const response = GET(new Request(`${origin}${path}?token_hash=${token}`));
    expect(response.status).toBe(200);
    expect(response.headers.get('cache-control')).toBe('private, no-store');
    expect(response.headers.get('referrer-policy')).toBe('no-referrer');
    expect(response.headers.get('content-security-policy')).toContain(
      "default-src 'none'"
    );
    expect(response.headers.get('set-cookie')).toBeNull();
    const html = await response.text();
    expect(html).toContain(`<form method="post" action="${path}">`);
    expect(html).toContain('autocomplete="new-password"');
    expect(html).not.toContain('<script');
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it('rejects missing or ambiguous link tokens without rendering the form', async () => {
    const response = GET(
      new Request(`${origin}${path}?token_hash=${token}&token_hash=${token}`)
    );
    expect(response.status).toBe(400);
    const html = await response.text();
    expect(html).not.toContain('<form');
    expect(html).not.toContain(token);
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it.each<Record<string, string>>([
    { password: 'short', confirm_password: 'short' },
    { password: ' '.repeat(8), confirm_password: ' '.repeat(8) },
    { confirm_password: 'different' },
    { password: '가'.repeat(25), confirm_password: '가'.repeat(25) },
    { token_hash: 'no' },
  ])(
    'validates password and request inputs before token verification',
    async (input) => {
      const response = await POST(submit(input));
      expect(response.status).toBe(400);
      expect(mocks.createClient).not.toHaveBeenCalled();
    }
  );

  it('refuses cross-origin forms even when the Origin is opaque', async () => {
    const response = await POST(submit({}, { 'sec-fetch-site': 'cross-site' }));
    expect(response.status).toBe(403);
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it('rejects an oversized encoded form before verification', async () => {
    const response = await POST(submit({ password: 'x'.repeat(2049) }));
    expect(response.status).toBe(400);
    expect(mocks.createClient).not.toHaveBeenCalled();
  });

  it('does not update the active browser identity for an expired token', async () => {
    mocks.verifyOtp.mockResolvedValue({
      data: { session: null, user: null },
      error: { code: 'otp_expired', message: 'private upstream information' },
    });
    const response = await POST(submit());
    expect(response.status).toBe(400);
    const html = await response.text();
    expect(html).toContain('유효하지 않습니다');
    expect(html).not.toContain(token);
    expect(html).not.toContain('private upstream information');
    expect(mocks.updateUser).not.toHaveBeenCalled();
    expect(mocks.signOut).not.toHaveBeenCalled();
    expect(response.headers.get('set-cookie')).toBeNull();
  });

  it('checks the identity of the recovery session before updating the password', async () => {
    mocks.verifyOtp.mockResolvedValue({
      data: { user, session: { user: { id: 'unexpected-user' } } },
      error: null,
    });
    expect((await POST(submit())).status).toBe(400);
    expect(mocks.updateUser).not.toHaveBeenCalled();
    expect(mocks.signOut).toHaveBeenCalledWith({ scope: 'local' });
  });

  it('uses only the verified one-time recovery session and redirects to a clean URL', async () => {
    const response = await POST(submit({ type: 'email', next: '/ignored' }));
    expect(response.status).toBe(303);
    expect(response.headers.get('location')).toBe(`${path}?status=complete`);
    expect(response.headers.get('set-cookie')).toBeNull();
    expect(mocks.createClient.mock.calls[0][2]).toEqual({
      auth: {
        persistSession: false,
        autoRefreshToken: false,
        detectSessionInUrl: false,
      },
    });
    expect(mocks.verifyOtp).toHaveBeenCalledExactlyOnceWith({
      token_hash: token,
      type: 'recovery',
    });
    expect(mocks.updateUser).toHaveBeenCalledExactlyOnceWith({ password });
    expect(mocks.signOut).toHaveBeenCalledExactlyOnceWith({ scope: 'local' });
    expect(mocks.verifyOtp.mock.invocationCallOrder[0]).toBeLessThan(
      mocks.updateUser.mock.invocationCallOrder[0]
    );
    expect(
      await GET(new Request(`${origin}${path}?status=complete`)).text()
    ).toContain('비밀번호를 변경했어요');
  });

  it('revokes the temporary session after an unsuccessful password update', async () => {
    mocks.updateUser.mockResolvedValue({
      error: { message: 'private upstream information' },
    });
    const response = await POST(submit());
    expect(response.status).toBe(400);
    expect(mocks.signOut).toHaveBeenCalledExactlyOnceWith({ scope: 'local' });
    const html = await response.text();
    expect(html).toContain('재설정 메일을 다시 요청해 주세요');
    expect(html).not.toContain('private upstream information');
    expect(html).not.toContain(password);
  });

  it('preserves a successful result if revoking the isolated session fails', async () => {
    mocks.signOut.mockRejectedValue(new Error('private upstream information'));
    const response = await POST(submit());
    expect(response.status).toBe(303);
    expect(response.headers.get('set-cookie')).toBeNull();
  });

  it('keeps a consumed token from updating the password again', async () => {
    expect((await POST(submit())).status).toBe(303);
    mocks.verifyOtp.mockResolvedValue({
      data: { user: null, session: null },
      error: { code: 'otp_expired' },
    });
    expect((await POST(submit())).status).toBe(400);
    expect(mocks.updateUser).toHaveBeenCalledOnce();
  });
});

describe('password recovery telemetry filter', () => {
  it('drops the recovery URL and sanitized route transaction name only', () => {
    expect(
      isPasswordRecoveryEvent({
        request: { url: `${origin}${path}?token_hash=${token}` },
      })
    ).toBe(true);
    expect(isPasswordRecoveryEvent({ transaction: `POST ${path}` })).toBe(true);
    expect(
      isPasswordRecoveryEvent({ request: { url: `${origin}/login` } })
    ).toBe(false);
  });
});
