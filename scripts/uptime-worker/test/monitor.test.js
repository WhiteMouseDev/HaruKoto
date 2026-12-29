import assert from "node:assert/strict";
import test from "node:test";

import { runCheck } from "../src/monitor.js";
import { createFixture, memoryStorage } from "./fixture.js";

const configFor = (fixture) => ({
  HEALTH_URL: fixture.healthUrl,
  DISCORD_WEBHOOK_URL: "https://discord.com/api/webhooks/123/example-secret",
  TEST_MODE: true,
});
const initialTime = Date.parse("2026-12-29T06:00:00Z");

test("two HTTP 503s produce a single outage followed by one HTTP 200 recovery", async (t) => {
  const fixture = await createFixture();
  t.after(fixture.close);
  const state = memoryStorage();
  const config = configFor(fixture);
  async function check(minute) {
    return runCheck(state, config, initialTime + minute * 60_000, fixture.fetch);
  }

  assert.equal((await check(0)).healthy, true);
  fixture.setHealth(503);
  assert.deepEqual((await check(2)).messages, []);
  assert.deepEqual(await check(2), { skipped: true });
  assert.deepEqual(await check(1), { skipped: true });
  assert.equal((await check(4)).messages[0].kind, "outage");
  assert.deepEqual((await check(6)).messages, []);
  fixture.setHealth(200);
  assert.equal((await check(8)).messages[0].kind, "recovery");
  assert.deepEqual((await check(10)).messages, []);
  assert.equal(fixture.healthRequests(), 6);
  assert.equal(fixture.received.length, 2);
  assert.match(fixture.received[0].content, /\[테스트\].*장애 감지\*\*\nHTTP 503/);
  assert.match(fixture.received[1].content, /\[테스트\].*정상 응답 확인\*\*\nHTTP 200/);
  assert.deepEqual(fixture.received[0].allowed_mentions, { parse: [] });
});

test("a failed Discord request is retried and a recovery waits for the outage notification", async (t) => {
  const fixture = await createFixture();
  t.after(fixture.close);
  const state = memoryStorage();
  const config = configFor(fixture);
  fixture.setHealth(503);
  await runCheck(state, config, initialTime, fixture.fetch);
  fixture.discordCodes.push(503);
  const outage = await runCheck(state, config, initialTime + 120_000, fixture.fetch);
  assert.equal(outage.deliveryError, "HTTP 503");
  assert.equal(fixture.received.length, 0);

  fixture.setHealth(200);
  const recovery = await runCheck(state, config, initialTime + 240_000, fixture.fetch);
  assert.deepEqual(recovery.messages.map((message) => message.kind), ["outage", "recovery"]);
  assert.equal(fixture.received.length, 2);
  assert.equal(recovery.deliveryError, undefined);
});

test("a timeout and a 200 from an invalid health body both count as failures", async (t) => {
  const fixture = await createFixture();
  t.after(fixture.close);
  const state = memoryStorage();
  const config = configFor(fixture);
  const first = await runCheck(state, config, initialTime, async () => {
    throw new DOMException("time expired", "TimeoutError");
  });
  assert.equal(first.reason, "응답 시간 초과");
  assert.deepEqual(first.messages, []);

  fixture.setHealth(200, JSON.stringify({ status: "unavailable" }));
  const second = await runCheck(state, config, initialTime + 120_000, fixture.fetch);
  assert.equal(second.reason, "상태 확인 응답 오류");
  assert.equal(second.messages[0].kind, "outage");
});
