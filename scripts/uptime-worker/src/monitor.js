const STATE_KEY = "uptime";
const HEALTH_TIMEOUT_MS = 5_000;
const DISCORD_TIMEOUT_MS = 5_000;
const FAILURE_LIMIT = 2;

function freshState() {
  return {
    lastCheck: -1,
    failures: 0,
    firstFailure: null,
    observed: { kind: "recovery" },
    delivered: "recovery",
    pending: null,
  };
}

async function readHealth(url, request) {
  try {
    const response = await request(url, {
      cache: "no-store",
      redirect: "manual",
      signal: AbortSignal.timeout(HEALTH_TIMEOUT_MS),
    });
    if (response.status !== 200) {
      await response.body?.cancel();
      return { healthy: false, reason: `HTTP ${response.status}` };
    }

    const body = await response.json();
    return body?.status === "ok"
      ? { healthy: true, reason: "HTTP 200" }
      : { healthy: false, reason: "상태 확인 응답 오류" };
  } catch (error) {
    if (error?.name === "TimeoutError" || error?.name === "AbortError") {
      return { healthy: false, reason: "응답 시간 초과" };
    }
    if (error instanceof SyntaxError) {
      return { healthy: false, reason: "상태 확인 응답 오류" };
    }
    return { healthy: false, reason: "연결 실패" };
  }
}

function recordCheck(state, sample, time) {
  state.lastCheck = time;
  if (sample.healthy) {
    state.failures = 0;
    state.firstFailure = null;
    if (state.observed.kind === "outage") {
      state.observed = { kind: "recovery", time, reason: sample.reason };
    }
    return;
  }

  state.firstFailure ??= time;
  state.failures = Math.min(state.failures + 1, FAILURE_LIMIT);
  if (state.failures === FAILURE_LIMIT && state.observed.kind === "recovery") {
    state.observed = {
      kind: "outage",
      time,
      firstFailure: state.firstFailure,
      reason: sample.reason,
    };
  }
}

function discordTarget(value) {
  try {
    const url = new URL(value);
    if (
      url.origin === "https://discord.com" &&
      !url.username &&
      !url.password &&
      /^\/api(?:\/v\d+)?\/webhooks\/\d+\/[\w-]+$/.test(url.pathname)
    ) {
      url.search = "";
      url.searchParams.set("wait", "true");
      url.hash = "";
      return url;
    }
  } catch {
    // Report a sanitized error without including the webhook URL.
  }
  throw new Error("Discord webhook 설정 오류");
}

function alertText(event, label, testMode) {
  const prefix = testMode === true || testMode === "true" ? "[테스트] " : "";
  const outage = event.kind === "outage";
  const title = outage ? "장애 감지" : "정상 응답 확인";
  const timestamp = Math.floor((event.firstFailure ?? event.time) / 1_000);
  const timeLabel = outage ? "최초 실패" : "복구 확인";
  return `**${prefix}${label} ${title}**\n${event.reason} · ${timeLabel} <t:${timestamp}:F>`;
}

async function postAlert(config, event, request) {
  const target = discordTarget(config.DISCORD_WEBHOOK_URL);
  try {
    const response = await request(target, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        content: alertText(event, config.MONITOR_LABEL ?? "하루코토 API", config.TEST_MODE),
        allowed_mentions: { parse: [] },
      }),
      redirect: "manual",
      signal: AbortSignal.timeout(DISCORD_TIMEOUT_MS),
    });
    if (response.status !== 200) {
      await response.body?.cancel();
      return { error: `HTTP ${response.status}` };
    }

    const message = await response.json();
    return typeof message?.id === "string" && typeof message?.channel_id === "string"
      ? { id: message.id, channelId: message.channel_id }
      : { error: "Discord 메시지 확인 응답 오류" };
  } catch {
    return { error: "Discord 연결 또는 응답 실패" };
  }
}

export async function runCheck(storage, config, time, request = globalThis.fetch) {
  const state = await storage.get(STATE_KEY) ?? freshState();
  if (time <= state.lastCheck) return { skipped: true };

  const sample = await readHealth(config.HEALTH_URL, request);
  recordCheck(state, sample, time);
  const result = { ...sample, failures: state.failures, messages: [] };

  for (let count = 0; count < 2; count++) {
    if (!state.pending && state.observed.kind !== state.delivered) {
      state.pending = state.observed;
    }
    await storage.put(STATE_KEY, state);
    if (!state.pending) return result;

    let delivery;
    try {
      delivery = await postAlert(config, state.pending, request);
    } catch {
      delivery = { error: "Discord webhook 설정 오류" };
    }
    if (delivery.error) {
      result.deliveryError = delivery.error;
      return result;
    }

    result.messages.push({ kind: state.pending.kind, ...delivery });
    state.delivered = state.pending.kind;
    state.pending = null;
  }

  await storage.put(STATE_KEY, state);
  return result;
}
