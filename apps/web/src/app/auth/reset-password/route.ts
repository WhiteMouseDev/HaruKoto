import { createClient } from '@supabase/supabase-js';
import { PASSWORD_RECOVERY_PATH } from '@/lib/password-recovery-path';

const MAX_FORM_BYTES = 2048;
const MIN_PASSWORD_LENGTH = 6;
const MAX_PASSWORD_BYTES = 72;
const INVALID_LINK =
  '재설정 링크가 만료되었거나 유효하지 않습니다. 새 메일을 요청해 주세요.';
const UPDATE_FAILED =
  '비밀번호를 변경하지 못했습니다. 재설정 메일을 다시 요청해 주세요.';
const INVALID_REQUEST =
  '요청을 처리하지 못했습니다. 재설정 링크를 다시 열어 주세요.';
const SECURITY_HEADERS = {
  'Cache-Control': 'private, no-store',
  'Content-Security-Policy':
    "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff',
  'X-Robots-Tag': 'noindex, nofollow',
};

function singleValue(params: URLSearchParams, name: string): string | null {
  const values = params.getAll(name);
  return values.length === 1 ? values[0] : null;
}

function isRecoveryToken(value: string | null): value is string {
  return value !== null && /^[A-Za-z0-9_-]{16,512}$/.test(value);
}

// This page is intentionally outside the app layout so the token URL is never
// rendered with analytics, third-party scripts, or shared auth client cookies.
function renderForm(status: number, message: string, token?: string) {
  const title =
    status === 200 && !token ? '비밀번호를 변경했어요' : '비밀번호 재설정';
  const content = token
    ? `<form method="post" action="${PASSWORD_RECOVERY_PATH}">
          <input type="hidden" name="token_hash" value="${token}">
          <label for="new-password">새 비밀번호</label>
          <input id="new-password" name="password" type="password" autocomplete="new-password"
            minlength="${MIN_PASSWORD_LENGTH}" maxlength="${MAX_PASSWORD_BYTES}" required>
          <label for="confirm-password">새 비밀번호 확인</label>
          <input id="confirm-password" name="confirm_password" type="password" autocomplete="new-password"
            minlength="${MIN_PASSWORD_LENGTH}" maxlength="${MAX_PASSWORD_BYTES}" required>
          <button type="submit">비밀번호 변경</button>
        </form>`
    : '<a href="/login">로그인으로 돌아가기</a>';

  return new Response(
    `<!doctype html>
<html lang="ko">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title} | 하루코토</title>
  <style>
    * { box-sizing: border-box }
    body { margin: 0; min-height: 100dvh; display: grid; place-items: center; padding: 24px; background: #fff8f9; color: #15141a; font: 16px/1.5 system-ui, sans-serif }
    main { width: min(100%, 400px); padding: 24px; border: 1px solid #e3e2e9; border-radius: 20px; background: white }
    h1 { margin: 0 0 8px; font-size: 24px }
    p { margin: 0 0 20px }
    form { display: grid; gap: 8px }
    label { font-weight: 600 }
    input { width: 100%; padding: 12px; border: 1px solid #8a8794; border-radius: 10px; color: inherit; font: inherit }
    input + label { margin-top: 8px }
    button { margin-top: 12px; min-height: 48px; border: 0; border-radius: 24px; background: #ff6a87; color: #15141a; font: inherit; font-weight: 600; cursor: pointer }
    a { color: #922342; font-weight: 600 }
    :focus-visible { outline: 3px solid #922342; outline-offset: 3px }
  </style>
</head>
<body>
  <main>
    <h1>${title}</h1>
    <p${status >= 400 ? ' role="alert"' : ''}>${message}</p>
    ${content}
  </main>
</body>
</html>`,
    {
      status,
      headers: {
        ...SECURITY_HEADERS,
        'Content-Type': 'text/html; charset=utf-8',
      },
    }
  );
}

async function readForm(request: Request): Promise<URLSearchParams | null> {
  const contentType = request.headers.get('content-type')?.split(';')[0].trim();
  if (contentType !== 'application/x-www-form-urlencoded' || !request.body)
    return null;

  const reader = request.body.getReader();
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let size = 0;
  let body = '';
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) return new URLSearchParams(body + decoder.decode());
      size += value.byteLength;
      if (size > MAX_FORM_BYTES) {
        await reader.cancel();
        return null;
      }
      body += decoder.decode(value, { stream: true });
    }
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

export function GET(request: Request) {
  const { searchParams } = new URL(request.url);
  const token = singleValue(searchParams, 'token_hash');
  if (isRecoveryToken(token)) {
    return renderForm(
      200,
      `새 비밀번호를 ${MIN_PASSWORD_LENGTH}자 이상 입력해 주세요.`,
      token
    );
  }
  if (
    !searchParams.has('token_hash') &&
    singleValue(searchParams, 'status') === 'complete'
  ) {
    return renderForm(200, '새 비밀번호로 로그인할 수 있습니다.');
  }
  return renderForm(400, INVALID_LINK);
}

export async function POST(request: Request) {
  const url = new URL(request.url);
  const origin = request.headers.get('origin');
  const fetchSite = request.headers.get('sec-fetch-site');
  // A no-referrer form navigation can have an opaque Origin. Fetch Metadata
  // still distinguishes same-origin submissions in browsers that send it.
  if (
    (fetchSite && fetchSite !== 'same-origin') ||
    (origin && origin !== 'null' && origin !== url.origin)
  ) {
    return renderForm(403, INVALID_REQUEST);
  }

  const form = await readForm(request);
  if (!form) return renderForm(400, INVALID_REQUEST);

  const token = singleValue(form, 'token_hash');
  if (!isRecoveryToken(token)) return renderForm(400, INVALID_LINK);

  const password = singleValue(form, 'password');
  const confirmation = singleValue(form, 'confirm_password');
  if (
    !password ||
    [...password].length < MIN_PASSWORD_LENGTH ||
    !password.trim()
  ) {
    return renderForm(
      400,
      `새 비밀번호를 ${MIN_PASSWORD_LENGTH}자 이상 입력해 주세요.`,
      token
    );
  }
  if (new TextEncoder().encode(password).byteLength > MAX_PASSWORD_BYTES) {
    return renderForm(
      400,
      '비밀번호가 너무 깁니다. 더 짧은 비밀번호를 입력해 주세요.',
      token
    );
  }
  if (password !== confirmation) {
    return renderForm(400, '두 비밀번호가 일치하지 않습니다.', token);
  }

  try {
    const auth = createClient(
      process.env.NEXT_PUBLIC_SUPABASE_URL!,
      process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!,
      {
        auth: {
          persistSession: false,
          autoRefreshToken: false,
          detectSessionInUrl: false,
        },
      }
    ).auth;
    const { data, error } = await auth.verifyOtp({
      token_hash: token,
      type: 'recovery',
    });
    if (error || !data.session) return renderForm(400, INVALID_LINK);

    try {
      if (!data.user || data.user.id !== data.session.user.id) {
        return renderForm(400, INVALID_LINK);
      }

      const { error: updateError } = await auth.updateUser({ password });
      if (updateError) return renderForm(400, UPDATE_FAILED);

      return new Response(null, {
        status: 303,
        headers: {
          ...SECURITY_HEADERS,
          Location: `${PASSWORD_RECOVERY_PATH}?status=complete`,
        },
      });
    } finally {
      try {
        await auth.signOut({ scope: 'local' });
      } catch {
        // Do not replace the update result if revoking this isolated session fails.
      }
    }
  } catch {
    // Upstream errors may include sensitive request details.
    return renderForm(503, UPDATE_FAILED);
  }
}
