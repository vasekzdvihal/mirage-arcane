// The Mac player: the iPad sends YouTube commands over the home network, and a player page
// open in the Mac browser plays them with YouTube's embedded player, signed in to the user's account.
import { timingSafeEqual } from "node:crypto";
import http from "node:http";
import { playerPage } from "./page.js";

export const SLOTS = ["music", "effect"] as const;
export type Slot = (typeof SLOTS)[number];

const VIDEO_ID = /^[A-Za-z0-9_-]{11}$/;
const PLAYING = 1;
const MAX_BODY = 4096;

/** YouTube player error codes, in words the person at the table can act on. */
const PLAYER_ERRORS: Record<number, string> = {
  2: "YouTube rejected the video id.",
  5: "The browser cannot play this video.",
  100: "The video does not exist or is private.",
  101: "The owner does not allow this video outside YouTube.",
  150: "The owner does not allow this video outside YouTube.",
};

interface SlotState {
  videoId: string | null;
  volume: number;
  state: number | null;
  error: string | null;
}

interface Waiter {
  resolve: () => void;
  reject: (error: HttpError) => void;
}

class HttpError extends Error {
  constructor(readonly status: number, message: string) {
    super(message);
  }
}

export interface PlayerOptions {
  token: string;
  /** How long a play command waits for the page to report playback. */
  playTimeoutMs?: number;
}

export function createPlayerServer({ token, playTimeoutMs = 15_000 }: PlayerOptions) {
  const pages = new Set<http.ServerResponse>();
  const waiters = new Map<number, Waiter>();
  const slots: Record<Slot, SlotState> = {
    music: { videoId: null, volume: 100, state: null, error: null },
    effect: { videoId: null, volume: 100, state: null, error: null },
  };
  let unlocked = false;
  let nextId = 1;

  const status = () => ({ page: pages.size > 0, unlocked, slots });

  function send(command: Record<string, unknown>) {
    const line = `data: ${JSON.stringify(command)}\n\n`;
    for (const page of pages) page.write(line);
  }

  function play(slot: Slot, videoId: string, volume: number): Promise<void> {
    if (pages.size === 0) throw new HttpError(503, "The player window is not open on the Mac.");
    if (!unlocked) throw new HttpError(409, "Click Start in the player window on the Mac to allow sound.");
    const id = nextId++;
    Object.assign(slots[slot], { videoId, volume, state: null, error: null });
    return new Promise<void>((resolve, reject) => {
      const timer = setTimeout(() => {
        waiters.delete(id);
        reject(new HttpError(504, "The player did not start in time."));
      }, playTimeoutMs);
      waiters.set(id, {
        resolve: () => (clearTimeout(timer), resolve()),
        reject: (error) => (clearTimeout(timer), reject(error)),
      });
      send({ id, slot, action: "play", videoId, volume });
    });
  }

  function stop(slot: Slot) {
    Object.assign(slots[slot], { videoId: null, state: null, error: null });
    send({ id: nextId++, slot, action: "stop" });
  }

  /** Reports come from the page. Each one may finish a waiting play command. */
  function report(message: { type?: string; slot?: string; id?: number; state?: number; code?: number; unlocked?: boolean }) {
    if (typeof message.unlocked === "boolean") unlocked = message.unlocked;
    const slot = SLOTS.find((s) => s === message.slot);
    if (message.type === "state" && slot && typeof message.state === "number") {
      slots[slot].state = message.state;
      if (message.state === PLAYING && message.id !== undefined) {
        waiters.get(message.id)?.resolve();
        waiters.delete(message.id);
      }
    }
    if (message.type === "error" && slot) {
      const text = PLAYER_ERRORS[message.code ?? -1] ?? `YouTube player error ${message.code}.`;
      slots[slot].error = text;
      if (message.id !== undefined) {
        waiters.get(message.id)?.reject(new HttpError(502, text));
        waiters.delete(message.id);
      }
    }
  }

  function authorized(request: http.IncomingMessage): boolean {
    const given = Buffer.from(request.headers.authorization ?? "");
    const expected = Buffer.from(`Bearer ${token}`);
    return given.length === expected.length && timingSafeEqual(given, expected);
  }

  const server = http.createServer(async (request, response) => {
    const url = new URL(request.url ?? "/", "http://player");
    const reply = (code: number, body: unknown) => {
      response.writeHead(code, { "content-type": "application/json", "cache-control": "no-store" });
      response.end(JSON.stringify(body));
    };
    try {
      // The page and its channel serve only this Mac. Everything else needs the key.
      if (url.pathname.startsWith("/player")) {
        if (!isLoopback(request.socket.remoteAddress)) throw new HttpError(403, "Only this Mac can open the player.");
        // Other web pages open in the same browser must not drive the player, directly or through DNS rebinding.
        const host = request.headers.host ?? "";
        if (!/^(127\.0\.0\.1|localhost)(:\d+)?$/.test(host)) throw new HttpError(403, "Open the player at 127.0.0.1.");
        const origin = request.headers.origin;
        if (origin !== undefined && origin !== `http://${host}`) throw new HttpError(403, "Only the player page can report.");
        if (url.pathname === "/player" && request.method === "GET") {
          response.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
          return response.end(playerPage);
        }
        if (url.pathname === "/player/events" && request.method === "GET") {
          response.writeHead(200, { "content-type": "text/event-stream", "cache-control": "no-store", connection: "keep-alive" });
          response.write("retry: 2000\n\n");
          pages.add(response);
          request.on("close", () => {
            pages.delete(response);
            if (pages.size === 0) unlocked = false;
          });
          for (const slot of SLOTS) {
            const { videoId, volume } = slots[slot];
            if (videoId) response.write(`data: ${JSON.stringify({ id: nextId++, slot, action: "play", videoId, volume })}\n\n`);
          }
          return;
        }
        if (url.pathname === "/player/report" && request.method === "POST") {
          report(JSON.parse(await readBody(request)));
          return reply(200, { ok: true });
        }
        throw new HttpError(404, "Not found.");
      }

      if (!url.pathname.startsWith("/api/")) throw new HttpError(404, "Not found.");
      if (!authorized(request)) throw new HttpError(401, "Wrong or missing Mac player key.");
      if (url.pathname === "/api/status" && request.method === "GET") return reply(200, status());

      const slot = SLOTS.find((s) => url.pathname === `/api/slots/${s}`);
      if (!slot) throw new HttpError(404, "Not found.");
      if (request.method === "DELETE") {
        stop(slot);
        return reply(200, status());
      }
      if (request.method === "PUT") {
        const body = JSON.parse(await readBody(request)) as { videoId?: unknown; volume?: unknown };
        if (typeof body.videoId !== "string" || !VIDEO_ID.test(body.videoId)) throw new HttpError(400, "videoId must be an 11-character YouTube id.");
        const volume = body.volume ?? 100;
        if (typeof volume !== "number" || !Number.isInteger(volume) || volume < 0 || volume > 100) {
          throw new HttpError(400, "volume must be a whole number from 0 to 100.");
        }
        await play(slot, body.videoId, volume);
        return reply(200, status());
      }
      throw new HttpError(405, "Method not allowed.");
    } catch (error) {
      if (error instanceof HttpError) return reply(error.status, { error: error.message });
      if (error instanceof SyntaxError) return reply(400, { error: "The body is not valid JSON." });
      return reply(500, { error: (error as Error).message });
    }
  });

  return { server, status };
}

function isLoopback(address: string | undefined): boolean {
  return address === "127.0.0.1" || address === "::1" || address === "::ffff:127.0.0.1";
}

function readBody(request: http.IncomingMessage): Promise<string> {
  return new Promise((resolve, reject) => {
    let body = "";
    request.setEncoding("utf8");
    request.on("data", (chunk: string) => {
      body += chunk;
      if (body.length > MAX_BODY) {
        reject(new HttpError(413, "The body is too large."));
        request.destroy();
      }
    });
    request.on("end", () => resolve(body));
    request.on("error", reject);
  });
}
