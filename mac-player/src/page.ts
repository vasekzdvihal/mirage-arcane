// The player page that stays open in a Chrome window on the Mac during a session.
// YouTube's rules apply: each player stays visible, at least 200 x 200 px, with nothing drawn over it.
export const playerPage = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Mirage Arcane player</title>
<style>
  :root { color-scheme: dark; --bg: #0f0d14; --text: #e8e2d4; --muted: #9a93a6; --accent: #dbad5c; }
  body { margin: 0; padding: 32px; background: var(--bg); color: var(--text); font: 16px/1.5 Georgia, serif; }
  h1 { margin: 0 0 4px; font-size: 26px; font-weight: 600; }
  p { margin: 0 0 24px; color: var(--muted); }
  button { font: inherit; font-size: 18px; padding: 12px 28px; border: 0; border-radius: 10px; background: var(--accent); color: #1a1408; cursor: pointer; }
  #status { margin: 16px 0 28px; color: var(--muted); }
  .slots { display: flex; flex-wrap: wrap; gap: 24px; }
  .slot h2 { margin: 0 0 8px; font-size: 16px; font-weight: 600; color: var(--muted); }
  .frame { width: 480px; height: 270px; background: #000; border-radius: 8px; overflow: hidden; }
</style>
</head>
<body>
<h1>Mirage Arcane player</h1>
<p>Keep this window open and visible while you play. The iPad controls it.</p>
<button id="start" type="button">Start</button>
<div id="status">Click Start once to allow sound.</div>
<div class="slots">
  <div class="slot"><h2>Music</h2><div class="frame"><div id="music"></div></div></div>
  <div class="slot"><h2>Effect</h2><div class="frame"><div id="effect"></div></div></div>
</div>
<script>
const players = {};
const pending = {};
const commandIds = {};
const statusLine = document.getElementById("status");
let apiReady = false;

function report(message) {
  fetch("/player/report", { method: "POST", body: JSON.stringify({ ...message, unlocked: navigator.userActivation.hasBeenActive }) });
}

function setStatus() {
  statusLine.textContent = navigator.userActivation.hasBeenActive
    ? "Sound is allowed. Waiting for the iPad."
    : "Click Start once to allow sound.";
}

document.getElementById("start").addEventListener("click", () => {
  setStatus();
  report({ type: "unlocked" });
  for (const slot of Object.keys(players)) {
    if (players[slot].getPlayerState && players[slot].getPlayerState() !== 1 && pending[slot]) players[slot].playVideo();
  }
});

function create(slot, command) {
  players[slot] = new YT.Player(slot, {
    width: 480, height: 270, videoId: command.videoId,
    playerVars: { autoplay: 1, playsinline: 1, rel: 0, origin: location.origin },
    events: {
      onReady: (event) => { event.target.setVolume(command.volume); event.target.playVideo(); },
      onStateChange: (event) => {
        if (event.data === 0) { event.target.seekTo(0); event.target.playVideo(); } // Loop until the next scene.
        report({ type: "state", slot, id: commandIds[slot], state: event.data });
      },
      onError: (event) => report({ type: "error", slot, id: commandIds[slot], code: event.data }),
    },
  });
}

function handle(command) {
  commandIds[command.slot] = command.id;
  const player = players[command.slot];
  if (command.action === "stop") {
    delete pending[command.slot];
    if (player && player.stopVideo) player.stopVideo();
    return;
  }
  pending[command.slot] = command;
  if (!apiReady) return;
  if (!player) return create(command.slot, command);
  player.setVolume(command.volume);
  player.loadVideoById(command.videoId);
}

window.onYouTubeIframeAPIReady = () => {
  apiReady = true;
  for (const command of Object.values(pending)) handle(command);
};

const api = document.createElement("script");
api.src = "https://www.youtube.com/iframe_api";
document.head.appendChild(api);

const events = new EventSource("/player/events");
events.onopen = () => report({ type: "hello" });
events.onmessage = (event) => handle(JSON.parse(event.data));
setStatus();
</script>
</body>
</html>
`;
