import assert from "node:assert/strict";
import http from "node:http";
import { after, before, test } from "node:test";
import { createPlayerServer } from "../dist/server.js";

const token = "test-key";
let server;
let base;

before(async () => {
  ({ server } = createPlayerServer({ token, playTimeoutMs: 300 }));
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => server.close());

const api = (method, path, body, key = token) =>
  fetch(base + path, {
    method,
    headers: key ? { authorization: `Bearer ${key}` } : {},
    body: body === undefined ? undefined : JSON.stringify(body),
  }).then(async (response) => ({ status: response.status, body: await response.json() }));

/** A fake player page: receives commands and reports back like the real one. */
function openPage() {
  const commands = [];
  const listeners = [];
  const request = http.get(`${base}/player/events`, (response) => {
    let buffer = "";
    response.setEncoding("utf8");
    response.on("data", (chunk) => {
      buffer += chunk;
      for (const block of buffer.split("\n\n").slice(0, -1)) {
        const data = block.split("\n").find((line) => line.startsWith("data: "));
        if (data) {
          const command = JSON.parse(data.slice(6));
          commands.push(command);
          listeners.splice(0).forEach((listener) => listener(command));
        }
      }
      buffer = buffer.slice(buffer.lastIndexOf("\n\n") + 2);
    });
  });
  return {
    commands,
    next: () => new Promise((resolve) => listeners.push(resolve)),
    report: (message) => fetch(`${base}/player/report`, { method: "POST", body: JSON.stringify(message) }),
    close: () => request.destroy(),
  };
}

const settle = () => new Promise((resolve) => setTimeout(resolve, 50));

test("the API needs the key", async () => {
  assert.equal((await api("GET", "/api/status", undefined, null)).status, 401);
  assert.equal((await api("GET", "/api/status", undefined, "wrong-key")).status, 401);
  assert.equal((await api("GET", "/api/status")).status, 200);
});

test("other web pages cannot drive the player page", async () => {
  const foreign = await fetch(`${base}/player/report`, {
    method: "POST", headers: { origin: "https://evil.example" }, body: JSON.stringify({ type: "hello", unlocked: true }),
  });
  assert.equal(foreign.status, 403);
  const rebound = await new Promise((resolve) => {
    http.get(`${base}/player`, { headers: { host: "evil.example:7420" } }, (response) => {
      response.resume();
      resolve(response.statusCode);
    });
  });
  assert.equal(rebound, 403);
  assert.equal((await api("GET", "/api/status")).body.unlocked, false);
});

test("bad input is rejected", async () => {
  assert.equal((await api("PUT", "/api/slots/music", { videoId: "not-an-id" })).status, 400);
  assert.equal((await api("PUT", "/api/slots/music", { videoId: "M7lc1UVf-VE", volume: 101 })).status, 400);
  assert.equal((await api("PUT", "/api/slots/lights", { videoId: "M7lc1UVf-VE" })).status, 404);
});

test("play explains a closed window and a locked page", async () => {
  const closed = await api("PUT", "/api/slots/music", { videoId: "M7lc1UVf-VE" });
  assert.equal(closed.status, 503);
  assert.match(closed.body.error, /not open/);

  const page = openPage();
  await settle();
  await page.report({ type: "hello", unlocked: false });
  const locked = await api("PUT", "/api/slots/music", { videoId: "M7lc1UVf-VE" });
  assert.equal(locked.status, 409);
  assert.match(locked.body.error, /Click Start/);
  page.close();
  await settle();
});

test("play waits until the page plays, and stop reaches the page", async () => {
  const page = openPage();
  await settle();
  await page.report({ type: "hello", unlocked: true });

  const command = page.next();
  const played = api("PUT", "/api/slots/effect", { videoId: "M7lc1UVf-VE", volume: 40 });
  const sent = await command;
  assert.deepEqual({ slot: sent.slot, action: sent.action, videoId: sent.videoId, volume: sent.volume },
    { slot: "effect", action: "play", videoId: "M7lc1UVf-VE", volume: 40 });
  await page.report({ type: "state", slot: "effect", id: sent.id, state: 1, unlocked: true });
  const result = await played;
  assert.equal(result.status, 200);
  assert.equal(result.body.slots.effect.videoId, "M7lc1UVf-VE");

  const stopCommand = page.next();
  assert.equal((await api("DELETE", "/api/slots/effect")).status, 200);
  assert.equal((await stopCommand).action, "stop");
  page.close();
  await settle();
});

test("player errors and timeouts come back in plain words", async () => {
  const page = openPage();
  await settle();
  await page.report({ type: "hello", unlocked: true });

  const command = page.next();
  const blocked = api("PUT", "/api/slots/music", { videoId: "aaaaaaaaaaa" });
  await page.report({ type: "error", slot: "music", id: (await command).id, code: 150, unlocked: true });
  const result = await blocked;
  assert.equal(result.status, 502);
  assert.match(result.body.error, /outside YouTube/);

  const silent = await api("PUT", "/api/slots/music", { videoId: "bbbbbbbbbbb" });
  assert.equal(silent.status, 504);
  page.close();
  await settle();
});

test("a reconnecting page gets the current videos again", async () => {
  const first = openPage();
  await settle();
  await first.report({ type: "hello", unlocked: true });
  const command = first.next();
  const played = api("PUT", "/api/slots/music", { videoId: "M7lc1UVf-VE" });
  await first.report({ type: "state", slot: "music", id: (await command).id, state: 1, unlocked: true });
  await played;
  first.close();
  await settle();

  const second = openPage();
  const replay = await second.next();
  assert.equal(replay.videoId, "M7lc1UVf-VE");
  second.close();
  await settle();
});
