import { createServer } from "node:http";
import { once } from "node:events";

export async function createFixture() {
  let nextHealth = { code: 200, body: JSON.stringify({ status: "ok" }) };
  let healthRequests = 0;
  const discordCodes = [];
  const received = [];

  const server = createServer(async (request, response) => {
    if (request.url === "/health") {
      healthRequests++;
      response.writeHead(nextHealth.code, { "Content-Type": "application/json" });
      response.end(nextHealth.body);
    } else if (request.url === "/discord?wait=true" && request.method === "POST") {
      let body = "";
      for await (const chunk of request) body += chunk;
      const status = discordCodes.shift() ?? 200;
      if (status === 200) received.push(JSON.parse(body));
      response.writeHead(status, { "Content-Type": "application/json" });
      response.end(JSON.stringify({ id: String(received.length), channel_id: "1" }));
    } else {
      response.writeHead(404).end();
    }
  });

  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const base = `http://127.0.0.1:${server.address().port}`;
  return {
    healthUrl: `${base}/health`,
    setHealth(code, body = JSON.stringify({ status: code === 200 ? "ok" : "error" })) {
      nextHealth = { code, body };
    },
    close: () => new Promise((resolve) => server.close(resolve)),
    received,
    discordCodes,
    healthRequests: () => healthRequests,
    fetch(input, init) {
      const url = new URL(input);
      if (url.hostname === "discord.com") {
        return fetch(`${base}/discord${url.search}`, init);
      }
      return fetch(input, init);
    },
  };
}

export function memoryStorage() {
  const data = new Map();
  return {
    async get(key) {
      return structuredClone(data.get(key));
    },
    async put(key, value) {
      data.set(key, structuredClone(value));
    },
  };
}
