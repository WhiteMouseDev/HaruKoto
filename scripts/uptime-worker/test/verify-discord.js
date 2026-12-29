import { runCheck } from "../src/monitor.js";
import { createFixture, memoryStorage } from "./fixture.js";

let webhook = process.env.DISCORD_WEBHOOK_URL;
if (!webhook && !process.stdin.isTTY) {
  let input = "";
  for await (const chunk of process.stdin) input += chunk;
  webhook = input.trim();
}

if (!webhook) {
  console.error("Provide DISCORD_WEBHOOK_URL through an environment variable or standard input.");
  process.exit(1);
}

const channel = process.env.DISCORD_CHANNEL_ID?.trim();
if (!/^\d{17,22}$/.test(channel ?? "")) {
  console.error("Set DISCORD_CHANNEL_ID to the intended operations channel ID.");
  process.exit(1);
}

async function confirmDestination() {
  const url = new URL(webhook);
  if (
    url.origin !== "https://discord.com" ||
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    !/^\/api(?:\/v\d+)?\/webhooks\/\d+\/[\w-]+$/.test(url.pathname)
  ) {
    return false;
  }
  const response = await fetch(url, {
    redirect: "manual",
    signal: AbortSignal.timeout(5_000),
  });
  if (!response.ok) {
    await response.body?.cancel();
    return false;
  }
  const target = await response.json();
  return target?.type === 1 && target?.channel_id === channel;
}

try {
  if (!(await confirmDestination())) {
    console.error("Discord did not confirm the intended channel. No test messages were sent.");
    process.exit(1);
  }
} catch {
  console.error("The webhook could not be verified. No test messages were sent.");
  process.exit(1);
}

const fixture = await createFixture();
const state = memoryStorage();
const config = {
  HEALTH_URL: fixture.healthUrl,
  DISCORD_WEBHOOK_URL: webhook,
  MONITOR_LABEL: "하루코토 API",
  TEST_MODE: true,
};

try {
  const start = Date.now() - 360_000;
  const steps = [
    { code: 503, expected: [] },
    { code: 503, expected: ["outage"] },
    { code: 503, expected: [] },
    { code: 200, expected: ["recovery"] },
    { code: 200, expected: [] },
  ];
  for (const [index, step] of steps.entries()) {
    fixture.setHealth(step.code);
    const result = await runCheck(state, config, start + index * 120_000);
    console.log(JSON.stringify({ fixtureStatus: step.code, ...result }));
    if (
      result.deliveryError ||
      result.messages.map((message) => message.kind).join() !== step.expected.join() ||
      result.messages.some((message) => message.channelId !== channel)
    ) {
      process.exitCode = 1;
      break;
    }
  }
} finally {
  await fixture.close();
}
