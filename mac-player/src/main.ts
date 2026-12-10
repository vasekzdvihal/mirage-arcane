#!/usr/bin/env node
// Starts the Mac player: the network API for the iPad, Bonjour discovery, and the player window in Chrome.
// Usage: node dist/main.js [--no-open]
import { execFileSync, spawn } from "node:child_process";
import { randomBytes } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { createPlayerServer } from "./server.js";

const PORT = 7420;
const SERVICE = "_mirage-player._tcp";
const configDir = join(homedir(), ".config", "mirage-arcane");
const configPath = join(configDir, "player.json");

function loadToken(): string {
  try {
    return (JSON.parse(readFileSync(configPath, "utf8")) as { token: string }).token;
  } catch {
    const token = randomBytes(24).toString("base64url");
    mkdirSync(configDir, { recursive: true, mode: 0o700 });
    writeFileSync(configPath, JSON.stringify({ token }, null, 2), { mode: 0o600 });
    return token;
  }
}

const token = loadToken();
const { server, status } = createPlayerServer({ token });
const host = `${execFileSync("scutil", ["--get", "LocalHostName"], { encoding: "utf8" }).trim()}.local`;

server.listen(PORT, () => {
  console.log(`Mac player is listening on ${host}:${PORT}.`);
  console.log(`Mac player key for the iPad (Setup > Mac player): ${token}`);
});

// dns-sd ships with macOS, so discovery needs no extra package.
const advert = spawn("dns-sd", ["-R", "Mirage Player", SERVICE, "local", String(PORT), `host=${host}`, `port=${PORT}`], {
  stdio: "ignore",
});
const shutdown = () => {
  advert.kill();
  process.exit(0);
};
// A crash must not leave an orphan advert, which makes the iPad see two players.
process.on("exit", () => advert.kill());
process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);

// A reloaded page reconnects by itself. Open a new window only when no page is connected.
if (!process.argv.includes("--no-open")) {
  setTimeout(() => {
    if (status().page) return;
    const url = `http://127.0.0.1:${PORT}/player`;
    // `open` needs no Automation permission. A failure must not stop the player.
    const opener = spawn("open", ["-na", "Google Chrome", "--args", "--new-window", url], { stdio: "ignore" });
    const manual = () => console.error(`Could not open Chrome. Open ${url} in Chrome yourself.`);
    opener.on("error", manual);
    opener.on("exit", (code) => { if (code !== 0) manual(); });
  }, 2500);
}
