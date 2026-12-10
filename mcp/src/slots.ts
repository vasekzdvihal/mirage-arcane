// Scene slots. Each slot is stored as a map with a "type", so new types need no migration.
// music: Spotify or YouTube. effect: YouTube over the music. wall: what the projector shows.
import { z } from "zod";

const volume = z.number().int().min(0).max(100);

const youtubeInput = z.object({
  type: z.literal("youtube"),
  video: z.string().min(1).describe("YouTube link or 11-character video id"),
  volume: volume.optional().describe("0 to 100. 100 when omitted"),
});

const spotifyInput = z.object({
  type: z.literal("spotify"),
  uri: z.string().regex(/^spotify:(playlist|album):[A-Za-z0-9]+$/).describe("Spotify playlist or album URI"),
  name: z.string().optional().describe("Playlist name, shown in the app"),
  shuffle: z.boolean().optional().describe("true when omitted"),
  volume: volume.nullable().optional().describe("Omit or null to leave the volume as it is"),
});

export const musicInput = z
  .discriminatedUnion("type", [spotifyInput, youtubeInput])
  .nullable()
  .optional()
  .describe("Music for the scene. null keeps the music that is already playing. YouTube plays on the Mac player and pauses Spotify");

export const effectInput = youtubeInput
  .nullable()
  .optional()
  .describe("A YouTube sound over the music, such as a thunderstorm. It loops until the next scene. null stops the previous effect");

type YouTubeInput = z.infer<typeof youtubeInput>;
type MusicInput = z.infer<typeof spotifyInput> | YouTubeInput;

const VIDEO_ID = /^[A-Za-z0-9_-]{11}$/;

/** Accepts a bare id or any common YouTube link. Mirrors YouTubeClip.videoID on the iPad. */
export function videoIdFrom(text: string): string | undefined {
  const trimmed = text.trim();
  if (VIDEO_ID.test(trimmed)) return trimmed;
  let url: URL;
  try {
    url = new URL(trimmed.includes("://") ? trimmed : `https://${trimmed}`);
  } catch {
    return undefined;
  }
  const host = url.hostname.toLowerCase();
  const parts = url.pathname.split("/").filter(Boolean);
  const valid = (candidate: string | null | undefined) => (candidate && VIDEO_ID.test(candidate) ? candidate : undefined);
  if (host === "youtu.be") return valid(parts[0]);
  if (host !== "youtube.com" && !host.endsWith(".youtube.com")) return undefined;
  if (parts[0] === "watch") return valid(url.searchParams.get("v"));
  if (parts.length >= 2 && ["embed", "shorts", "live", "v"].includes(parts[0]!)) return valid(parts[1]);
  return undefined;
}

/** Test runs use a fake oEmbed server. Only a loopback address is accepted. */
function oembedBase(): string {
  const value = process.env.MIRAGE_OEMBED_TEST_URL;
  if (!value) return "https://www.youtube.com/oembed";
  const url = new URL(value);
  if (url.protocol !== "http:" || url.hostname !== "127.0.0.1") throw new Error("Bad MIRAGE_OEMBED_TEST_URL.");
  return url.toString();
}

/**
 * Checks the video with YouTube's public oEmbed endpoint and returns its title.
 * YouTube answers 401 or 403 for private videos and videos that do not allow embedding,
 * and 400 or 404 for missing ones (checked 2026-11-15: an unknown id gives 400).
 * A network failure keeps the scene usable without a title.
 */
async function youtubeTitle(videoId: string): Promise<string | null> {
  const url = new URL(oembedBase());
  url.searchParams.set("url", `https://www.youtube.com/watch?v=${videoId}`);
  url.searchParams.set("format", "json");
  let response: Response;
  try {
    response = await fetch(url, { signal: AbortSignal.timeout(8000) });
  } catch {
    return null;
  }
  if ([400, 401, 403, 404].includes(response.status)) {
    throw new Error(`YouTube video ${videoId} is private, missing, or does not allow playing outside YouTube.`);
  }
  if (!response.ok) return null;
  return ((await response.json()) as { title?: string }).title ?? null;
}

async function youtubeSlot(input: YouTubeInput) {
  const videoId = videoIdFrom(input.video);
  if (!videoId) throw new Error(`"${input.video}" is not a YouTube video link or id.`);
  return { type: "youtube", videoId, title: await youtubeTitle(videoId), volume: input.volume ?? 100 };
}

export async function musicSlot(input: MusicInput | null) {
  if (input === null) return null;
  if (input.type === "youtube") return youtubeSlot(input);
  return { type: "spotify", uri: input.uri, name: input.name ?? null, shuffle: input.shuffle ?? true, volume: input.volume ?? null };
}

export async function effectSlot(input: YouTubeInput | null) {
  return input === null ? null : youtubeSlot(input);
}

export const imageWall = (hash: string) => ({ type: "image", hash });
